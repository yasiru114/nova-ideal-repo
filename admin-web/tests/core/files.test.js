import { describe, expect, it, vi } from 'vitest';

import { normaliseBaseUrl, toWebSocketUrl } from '../../src/config.js';
import { createObjectUrl, downloadBlob, previewKind, safeFileName } from '../../src/core/files.js';

describe('previewKind', () => {
  it('allows only PDF, PNG and JPEG to be shown in the page', () => {
    expect(previewKind('application/pdf')).toBe('pdf');
    expect(previewKind('image/png')).toBe('image');
    expect(previewKind('IMAGE/JPEG; charset=binary')).toBe('image');
  });

  it('refuses types a browser could run as a page of this site', () => {
    expect(previewKind('text/html')).toBeNull();
    expect(previewKind('image/svg+xml')).toBeNull();
    expect(previewKind('application/xhtml+xml')).toBeNull();
    expect(previewKind(null)).toBeNull();
  });
});

describe('createObjectUrl', () => {
  it('creates a temporary address and releases it once', () => {
    const file = createObjectUrl(new Blob(['%PDF']), 'application/pdf');
    expect(file.url).toMatch(/^blob:/);
    expect(file.kind).toBe('pdf');

    file.revoke();
    file.revoke();
    expect(URL.revokeObjectURL).toHaveBeenCalledTimes(1);
    expect(URL.revokeObjectURL).toHaveBeenCalledWith(file.url);
  });

  it('labels a preview with the checked type', () => {
    createObjectUrl(new Blob(['x'], { type: 'text/html' }), 'image/png');
    expect(URL.createObjectURL.mock.calls[0][0].type).toBe('image/png');
  });

  it('reports no preview kind for other types', () => {
    expect(createObjectUrl(new Blob(['<html>']), 'text/html').kind).toBeNull();
  });
});

describe('safeFileName', () => {
  it('removes characters that are not allowed in file names', () => {
    expect(safeFileName('trips: 2026/11 "final".csv')).toBe('trips_ 2026_11 _final_.csv');
    expect(safeFileName('..\\..\\evil.csv')).toBe('_.._evil.csv');
  });

  it('falls back when nothing is left', () => {
    expect(safeFileName('')).toBe('download');
    expect(safeFileName(null, 'report.csv')).toBe('report.csv');
  });
});

describe('downloadBlob', () => {
  it('clicks a temporary link and releases the address afterwards', () => {
    vi.useFakeTimers();
    const clicked = [];
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function record() {
      clicked.push({ href: this.href, download: this.download, attached: this.isConnected });
    });

    downloadBlob(new Blob(['a,b']), 'trips/2026.csv');

    expect(click).toHaveBeenCalledTimes(1);
    expect(clicked[0].href).toMatch(/^blob:/);
    expect(clicked[0].download).toBe('trips_2026.csv');
    expect(clicked[0].attached).toBe(true);
    expect(document.querySelector('a')).toBeNull();

    expect(URL.revokeObjectURL).not.toHaveBeenCalled();
    vi.advanceTimersByTime(10_000);
    expect(URL.revokeObjectURL).toHaveBeenCalledWith(clicked[0].href);
  });
});

describe('configuration', () => {
  it('uses the default backend address when none is configured', () => {
    expect(normaliseBaseUrl(undefined)).toBe('http://localhost:8085');
    expect(normaliseBaseUrl('  ')).toBe('http://localhost:8085');
  });

  it('drops trailing slashes', () => {
    expect(normaliseBaseUrl('https://api.novasys.lk//')).toBe('https://api.novasys.lk');
  });

  it('derives the WebSocket address', () => {
    expect(toWebSocketUrl('http://localhost:8085')).toBe('ws://localhost:8085/ws');
    expect(toWebSocketUrl('https://api.novasys.lk')).toBe('wss://api.novasys.lk/ws');
  });
});
