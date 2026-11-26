// Protected files (driver documents, CSV exports) are fetched with the bearer token as blobs.
// These helpers turn a blob into something the page can show or download, and make sure the
// temporary object URL is released afterwards.

// The only types shown inside the page. Anything else is offered as a download only, so a file
// that claims another type can never be rendered (and run) as a document of this site.
const PREVIEW_TYPES = {
  'application/pdf': 'pdf',
  'image/png': 'image',
  'image/jpeg': 'image',
};

/** 'pdf', 'image', or null when the file must not be shown in the page. */
export function previewKind(contentType) {
  return PREVIEW_TYPES[String(contentType ?? '').split(';')[0].trim().toLowerCase()] ?? null;
}

/**
 * Creates a temporary address for a blob. Call revoke() when the viewer closes.
 * For previews the blob is re-labelled with the checked type, so the browser cannot be talked
 * into treating it as anything else.
 */
export function createObjectUrl(blob, contentType = null) {
  const kind = previewKind(contentType);
  const safeBlob = kind ? new Blob([blob], { type: String(contentType).split(';')[0].trim().toLowerCase() }) : blob;
  const url = URL.createObjectURL(safeBlob);
  let revoked = false;
  return {
    url,
    kind,
    revoke() {
      if (!revoked) {
        revoked = true;
        URL.revokeObjectURL(url);
      }
    },
  };
}

/** Removes characters that are not allowed in file names on Windows, macOS or Linux. */
export function safeFileName(name, fallback = 'download') {
  const cleaned = String(name ?? '')
    .replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_')
    .replace(/^\.+/, '')
    .trim();
  return cleaned || fallback;
}

/** Saves a blob through the browser's download dialog, then releases the temporary address. */
export function downloadBlob(blob, fileName, documentObject = document) {
  const url = URL.createObjectURL(blob);
  const link = documentObject.createElement('a');
  link.href = url;
  link.download = safeFileName(fileName);
  link.hidden = true;
  documentObject.body.appendChild(link);
  link.click();
  link.remove();
  // The download starts asynchronously; release the address once the browser has taken the data.
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}
