import '../core/config/app_config.dart';

/// Why a chosen file cannot be uploaded as a driver document.
enum UploadProblem {
  /// Not a PDF, JPG or PNG.
  wrongType,

  /// Larger than the server's limit.
  tooLarge,

  /// The file has no content.
  empty,
}

/// Checks a chosen file on the device, before anything is sent, so the
/// driver is told at once instead of waiting for a long upload to fail.
/// Returns null when the file may be uploaded. Pure Dart.
///
/// [size] is null when the device does not report it; the size is then
/// checked again after the file has been read.
UploadProblem? checkDocumentFile({required String extension, int? size}) {
  if (!AppConfig.documentExtensions.contains(extension.toLowerCase())) {
    return UploadProblem.wrongType;
  }
  if (size == null) return null;
  if (size <= 0) return UploadProblem.empty;
  if (size > AppConfig.maxUploadBytes) return UploadProblem.tooLarge;
  return null;
}
