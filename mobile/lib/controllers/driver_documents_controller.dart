import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';
import '../models/driver_document.dart';
import '../models/driver_profile.dart';
import '../models/enums.dart';
import '../services/driver_profile_api.dart';
import '../services/file_picker_service.dart';
import 'base_controller.dart';
import 'document_rules.dart';
import 'driver_profile_controller.dart';

export 'document_rules.dart' show UploadProblem;

/// How an attempt to upload a document ended.
class UploadOutcome {
  /// The file is on the server.
  const UploadOutcome.done(DriverDocument this.document)
    : cancelled = false,
      problem = null,
      error = null,
      fileName = null;

  /// The driver closed the file chooser, or another upload is running.
  const UploadOutcome.cancelled()
    : cancelled = true,
      document = null,
      problem = null,
      error = null,
      fileName = null;

  /// The file was refused on the device; nothing was sent.
  const UploadOutcome.refused(UploadProblem this.problem, this.fileName)
    : cancelled = false,
      document = null,
      error = null;

  /// The server (or the network) refused it; [error] carries the message.
  const UploadOutcome.failed(ApiException this.error)
    : cancelled = false,
      document = null,
      problem = null,
      fileName = null;

  final bool cancelled;
  final DriverDocument? document;
  final UploadProblem? problem;
  final ApiException? error;
  final String? fileName;

  bool get ok => document != null;
}

/// The driver's verification documents: the list, uploading one, and
/// sending them for review.
class DriverDocumentsController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  DriverDocumentsController({
    required this._api,
    required this._picker,
    required this._profile,
  });

  final DriverProfileApi _api;
  final FilePickerService _picker;
  final DriverProfileController _profile;

  /// One row per kind of document, required ones first.
  List<DocumentSlot> slots = [];

  /// The row that is uploading right now, to show its progress.
  DocumentType? uploading;

  int get requiredCount => slots.where((slot) => slot.required).length;

  int get requiredAdded =>
      slots.where((slot) => slot.required && slot.isAdded).length;

  /// Rejected files the driver has not replaced yet.
  List<DocumentSlot> get rejected => [
    for (final slot in slots)
      if (slot.document?.isRejected ?? false) slot,
  ];

  /// True once every required document has a file.
  bool get canSubmit =>
      slots.isNotEmpty && requiredAdded == requiredCount && uploading == null;

  Future<void> load() => runLoad(() async {
    slots = await _api.documents();
  });

  /// Lets the driver choose a file for [type], checks it on the device and
  /// uploads it.
  Future<UploadOutcome> upload(DocumentType type) async {
    if (uploading != null) return const UploadOutcome.cancelled();
    uploading = type;
    notify();
    try {
      final file = await _picker.pick(
        extensions: AppConfig.documentExtensions,
      );
      if (file == null) return const UploadOutcome.cancelled();
      var problem = checkDocumentFile(
        extension: file.extension,
        size: file.size,
      );
      if (problem != null) return UploadOutcome.refused(problem, file.name);
      final bytes = await file.read();
      // The size is checked again on what was read, for devices that do
      // not report it beforehand.
      problem = checkDocumentFile(
        extension: file.extension,
        size: bytes.length,
      );
      if (problem != null) return UploadOutcome.refused(problem, file.name);
      // The answer is the whole list again, with the new file in it.
      slots = await _api.uploadDocument(
        type: type,
        fileName: file.name,
        bytes: bytes,
      );
      final document = _documentOf(type);
      if (document == null) {
        return UploadOutcome.failed(
          const ApiException.unexpected(
            'The file was sent, but the server did not list it. '
            'Try again.',
          ),
        );
      }
      return UploadOutcome.done(document);
    } on ApiException catch (e) {
      return UploadOutcome.failed(e);
    } catch (e) {
      return UploadOutcome.failed(
        const ApiException.unexpected(
          'The file could not be read. Choose it again.',
        ),
      );
    } finally {
      uploading = null;
      notify();
    }
  }

  DriverDocument? _documentOf(DocumentType type) {
    for (final slot in slots) {
      if (slot.docType == type) return slot.document;
    }
    return null;
  }

  /// Sends the documents to an administrator. The answer is the updated
  /// profile, which moves the driver to the "Under review" screen.
  Future<ActionResult<DriverProfile>> submit() => runAction(() async {
    final updated = await _api.submitDocuments();
    _profile.apply(updated);
    return updated;
  });
}
