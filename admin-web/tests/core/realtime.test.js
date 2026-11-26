import { beforeEach, describe, expect, it, vi } from 'vitest';

import { RealtimeStatus, createRealtime } from '../../src/core/realtime.js';

/** Stands in for the STOMP client: the test decides when it connects and drops. */
function fakeStompClient(config) {
  const client = {
    config,
    connected: false,
    connectHeaders: null,
    subscriptions: [],
    activate: vi.fn(),
    deactivate: vi.fn(),
    subscribe: vi.fn((destination, callback) => {
      const subscription = { destination, callback, unsubscribe: vi.fn() };
      client.subscriptions.push(subscription);
      return subscription;
    }),
    connect() {
      config.beforeConnect();
      client.connected = true;
      config.onConnect();
    },
    drop() {
      client.connected = false;
      config.onWebSocketClose();
    },
    deliver(destination, body) {
      client.subscriptions.filter((entry) => entry.destination === destination).at(-1).callback({ body });
    },
  };
  return client;
}

describe('realtime client', () => {
  let stomp;
  let realtime;
  let token;

  beforeEach(() => {
    token = 'jwt-live';
    stomp = null;
    realtime = createRealtime({
      url: 'ws://api.test/ws',
      getToken: () => token,
      createClient: (config) => {
        stomp = fakeStompClient(config);
        return stomp;
      },
    });
  });

  it('is offline until connect() is called', () => {
    expect(realtime.getStatus()).toBe(RealtimeStatus.OFFLINE);
    expect(stomp).toBeNull();
  });

  it('connects once, with the bearer token of the moment', () => {
    realtime.connect();
    realtime.connect();
    expect(stomp.activate).toHaveBeenCalledTimes(1);
    expect(stomp.config.brokerURL).toBe('ws://api.test/ws');
    expect(realtime.getStatus()).toBe(RealtimeStatus.CONNECTING);

    token = 'jwt-newer';
    stomp.connect();
    expect(stomp.connectHeaders).toEqual({ Authorization: 'Bearer jwt-newer' });
    expect(realtime.isLive()).toBe(true);
  });

  it('never installs a debug hook, because the CONNECT frame carries the token', () => {
    realtime.connect();
    expect(stomp.config.debug).toBeUndefined();
  });

  it('delivers parsed messages and ignores bodies that are not JSON', () => {
    const handler = vi.fn();
    realtime.subscribe('/topic/admin/live', handler);
    realtime.connect();
    stomp.connect();

    stomp.deliver('/topic/admin/live', '{"type":"LOCATION","tripId":4}');
    stomp.deliver('/topic/admin/live', 'not json');

    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler).toHaveBeenCalledWith({ type: 'LOCATION', tripId: 4 });
  });

  it('subscribes at once when the connection is already live', () => {
    realtime.connect();
    stomp.connect();
    realtime.subscribe('/user/queue/notifications', vi.fn());
    expect(stomp.subscribe).toHaveBeenCalledWith('/user/queue/notifications', expect.any(Function));
  });

  it('reports a dropped connection, restores subscriptions and announces the reconnect', () => {
    const statuses = [];
    const onReconnect = vi.fn();
    const handler = vi.fn();
    realtime.onStatus((status) => statuses.push(status));
    realtime.onReconnect(onReconnect);
    realtime.subscribe('/topic/admin/live', handler);

    realtime.connect();
    stomp.connect();
    expect(onReconnect).not.toHaveBeenCalled();

    stomp.drop();
    expect(realtime.getStatus()).toBe(RealtimeStatus.RECONNECTING);

    stomp.connect();
    expect(onReconnect).toHaveBeenCalledTimes(1);
    expect(stomp.subscribe).toHaveBeenCalledTimes(2);
    stomp.deliver('/topic/admin/live', '{"type":"SOS_RAISED"}');
    expect(handler).toHaveBeenCalledWith({ type: 'SOS_RAISED' });
    expect(statuses).toEqual(['offline', 'connecting', 'live', 'reconnecting', 'live']);
  });

  it('stays "connecting" when the first attempt fails', () => {
    realtime.connect();
    stomp.drop();
    expect(realtime.getStatus()).toBe(RealtimeStatus.CONNECTING);
  });

  it('ends a subscription when its page is disposed', () => {
    const handler = vi.fn();
    const unsubscribe = realtime.subscribe('/topic/admin/live', handler);
    realtime.connect();
    stomp.connect();

    unsubscribe();
    expect(stomp.subscriptions[0].unsubscribe).toHaveBeenCalledTimes(1);

    // After a reconnect the ended subscription is not restored.
    stomp.drop();
    stomp.connect();
    expect(stomp.subscribe).toHaveBeenCalledTimes(1);
  });

  it('tells listeners when the server refuses the connection', () => {
    const onRefused = vi.fn();
    const stop = realtime.onRefused(onRefused);
    realtime.connect();
    stomp.config.onStompError({ headers: { message: 'Access denied' } });
    expect(onRefused).toHaveBeenCalledTimes(1);

    stop();
    stomp.config.onStompError({});
    expect(onRefused).toHaveBeenCalledTimes(1);
  });

  it('reconnect() opens a new connection with the new token and keeps the subscriptions', () => {
    const handler = vi.fn();
    const onReconnect = vi.fn();
    const onRefused = vi.fn();
    const statuses = [];
    realtime.subscribe('/topic/admin/live', handler);
    realtime.onReconnect(onReconnect);
    realtime.onRefused(onRefused);
    realtime.connect();
    stomp.connect();
    const first = stomp;
    realtime.onStatus((status) => statuses.push(status));

    token = 'jwt-after-password-change';
    realtime.reconnect();

    expect(stomp).not.toBe(first);
    expect(first.deactivate).toHaveBeenCalledTimes(1);
    expect(stomp.activate).toHaveBeenCalledTimes(1);
    expect(realtime.getStatus()).toBe(RealtimeStatus.RECONNECTING);

    // The old connection closing, or the server refusing its old token, no longer counts.
    first.drop();
    first.config.onStompError({});
    expect(onRefused).not.toHaveBeenCalled();

    stomp.connect();
    expect(stomp.connectHeaders).toEqual({ Authorization: 'Bearer jwt-after-password-change' });
    expect(stomp.subscribe).toHaveBeenCalledWith('/topic/admin/live', expect.any(Function));
    stomp.deliver('/topic/admin/live', '{"type":"TRIP_STATUS"}');
    expect(handler).toHaveBeenCalledWith({ type: 'TRIP_STATUS' });
    // Events may have been missed in between, so pages are told to reload.
    expect(onReconnect).toHaveBeenCalledTimes(1);
    expect(statuses).toEqual(['live', 'reconnecting', 'live']);
  });

  it('reconnect() does nothing while signed out', () => {
    realtime.reconnect();
    expect(stomp).toBeNull();
    expect(realtime.getStatus()).toBe(RealtimeStatus.OFFLINE);
  });

  it('disconnect() closes the connection and forgets every subscription', () => {
    realtime.subscribe('/topic/admin/live', vi.fn());
    realtime.connect();
    stomp.connect();
    const first = stomp;

    realtime.disconnect();
    expect(first.deactivate).toHaveBeenCalledTimes(1);
    expect(realtime.getStatus()).toBe(RealtimeStatus.OFFLINE);

    // A later sign-in starts from scratch.
    realtime.connect();
    stomp.connect();
    expect(stomp).not.toBe(first);
    expect(stomp.subscribe).not.toHaveBeenCalled();
  });
});
