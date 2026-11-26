// Real-time client: STOMP over WebSocket (see docs/CLIENT_GUIDE.md, section 6).
//
// Controllers subscribe to a destination and get parsed JSON messages. The connection reconnects by
// itself; subscriptions are remembered and restored, and listeners are told when a connection comes
// back so they can reload their data over REST.
//
// The STOMP debug hook is deliberately left unset: the CONNECT frame contains the bearer token and
// must never be written to the console.

import { Client } from '@stomp/stompjs';

export const RealtimeStatus = Object.freeze({
  OFFLINE: 'offline', // not started (signed out)
  CONNECTING: 'connecting', // first attempt in progress
  LIVE: 'live', // connected, events are flowing
  RECONNECTING: 'reconnecting', // connection lost, retrying
});

const RECONNECT_DELAY_MS = 5000;

export function createRealtime({ url, getToken, createClient = (config) => new Client(config) }) {
  const subscriptions = new Set(); // { destination, handler, stompSubscription }
  const statusListeners = new Set();
  const reconnectListeners = new Set();
  const refusedListeners = new Set();
  let client = null;
  let status = RealtimeStatus.OFFLINE;
  let connectedBefore = false;

  function setStatus(next) {
    if (status !== next) {
      status = next;
      for (const listener of [...statusListeners]) {
        listener(status);
      }
    }
  }

  function attach(entry) {
    entry.stompSubscription = client.subscribe(entry.destination, (message) => {
      let data;
      try {
        data = JSON.parse(message.body);
      } catch {
        return; // not JSON: nothing a page could use
      }
      entry.handler(data);
    });
  }

  function onConnected() {
    for (const entry of subscriptions) {
      attach(entry);
    }
    setStatus(RealtimeStatus.LIVE);
    if (connectedBefore) {
      for (const listener of [...reconnectListeners]) {
        listener();
      }
    }
    connectedBefore = true;
  }

  function onClosed() {
    for (const entry of subscriptions) {
      entry.stompSubscription = null;
    }
    if (client) {
      setStatus(connectedBefore ? RealtimeStatus.RECONNECTING : RealtimeStatus.CONNECTING);
    }
  }

  /** Creates a STOMP client and starts it. A client that has been replaced no longer reports anything. */
  function open() {
    const opened = createClient({
      brokerURL: url,
      reconnectDelay: RECONNECT_DELAY_MS,
      // Read the token at each attempt so a reconnect never uses a stale one.
      beforeConnect: () => {
        opened.connectHeaders = { Authorization: `Bearer ${getToken() ?? ''}` };
      },
      onConnect: () => {
        if (client === opened) {
          onConnected();
        }
      },
      onWebSocketClose: () => {
        if (client === opened) {
          onClosed();
        }
      },
      onStompError: () => {
        // The server refuses the CONNECT frame when the token is not valid any more.
        if (client === opened) {
          for (const listener of [...refusedListeners]) {
            listener();
          }
        }
      },
    });
    client = opened;
    opened.activate();
  }

  return {
    /** Opens the connection. Safe to call more than once. */
    connect() {
      if (client) {
        return;
      }
      connectedBefore = false;
      setStatus(RealtimeStatus.CONNECTING);
      open();
    },

    /**
     * Closes the connection and opens a new one with the token of the moment, keeping every
     * subscription. Used when the token was replaced (after a password change): the server only
     * checks the token when a connection is opened.
     */
    reconnect() {
      if (!client) {
        return;
      }
      const closing = client;
      for (const entry of subscriptions) {
        entry.stompSubscription = null;
      }
      setStatus(connectedBefore ? RealtimeStatus.RECONNECTING : RealtimeStatus.CONNECTING);
      open();
      closing.deactivate();
    },

    /** Closes the connection and forgets every subscription (used at sign-out). */
    disconnect() {
      const closing = client;
      client = null;
      subscriptions.clear();
      setStatus(RealtimeStatus.OFFLINE);
      if (closing) {
        closing.deactivate();
      }
    },

    /**
     * Listens to a destination such as /topic/admin/live. The handler receives the parsed message.
     * Returns a function that ends the subscription; controllers call it from dispose().
     */
    subscribe(destination, handler) {
      const entry = { destination, handler, stompSubscription: null };
      subscriptions.add(entry);
      if (client?.connected) {
        attach(entry);
      }
      return () => {
        subscriptions.delete(entry);
        if (entry.stompSubscription && client?.connected) {
          entry.stompSubscription.unsubscribe();
        }
        entry.stompSubscription = null;
      };
    },

    getStatus: () => status,
    isLive: () => status === RealtimeStatus.LIVE,

    /** Calls the listener now and on every status change. Returns an unsubscribe function. */
    onStatus(listener) {
      statusListeners.add(listener);
      listener(status);
      return () => statusListeners.delete(listener);
    },

    /** Called when the connection is back after a drop: reload over REST, events were missed. */
    onReconnect(listener) {
      reconnectListeners.add(listener);
      return () => reconnectListeners.delete(listener);
    },

    /** Called when the server refuses the connection (usually an expired token). */
    onRefused(listener) {
      refusedListeners.add(listener);
      return () => refusedListeners.delete(listener);
    },
  };
}
