import 'enums.dart';
import 'json.dart';

/// One uploaded file and what the administrator decided about it
/// (`DocumentDto`).
class DriverDocument {
  const DriverDocument({
    required this.id,
    this.docType,
    this.label,
    this.required = false,
    this.fileName,
    this.contentType,
    this.sizeBytes,
    this.status,
    this.reviewNote,
    this.uploadedAt,
  });

  factory DriverDocument.fromJson(JsonMap json) => DriverDocument(
    id: asInt(json['id']) ?? 0,
    docType: parseWire(DocumentType.values, json['docType']),
    label: asString(json['label']),
    required: asBool(json['required']),
    fileName: asString(json['fileName']),
    contentType: asString(json['contentType']),
    sizeBytes: asInt(json['sizeBytes']),
    status: parseWire(DocumentStatus.values, json['status']),
    reviewNote: asString(json['reviewNote']),
    uploadedAt: asInstant(json['uploadedAt']),
  );

  final int id;
  final DocumentType? docType;
  final String? label;
  final bool required;
  final String? fileName;
  final String? contentType;
  final int? sizeBytes;
  final DocumentStatus? status;

  /// Why the administrator rejected this file.
  final String? reviewNote;
  final DateTime? uploadedAt;

  bool get isRejected => status == DocumentStatus.rejected;

  bool get isApproved => status == DocumentStatus.approved;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'docType': docType?.wire,
    'label': label,
    'required': required,
    'fileName': fileName,
    'contentType': contentType,
    'sizeBytes': sizeBytes,
    'status': status?.wire,
    'reviewNote': reviewNote,
    'uploadedAt': uploadedAt?.toIso8601String(),
  });
}

/// One row of the verification screen (`DocumentSlot`): a kind of
/// document and, once the driver has added it, the file.
class DocumentSlot {
  const DocumentSlot({
    this.docType,
    this.label,
    this.required = false,
    this.document,
  });

  factory DocumentSlot.fromJson(JsonMap json) => DocumentSlot(
    docType: parseWire(DocumentType.values, json['docType']),
    label: asString(json['label']),
    required: asBool(json['required']),
    document: asObject(json['document'], DriverDocument.fromJson),
  );

  final DocumentType? docType;

  /// The server's name for the document, for example "Driving licence".
  final String? label;
  final bool required;

  /// Null until a file has been uploaded.
  final DriverDocument? document;

  bool get isAdded => document != null;

  /// A rejected file has to be replaced before the driver can resubmit.
  bool get needsNewFile => document == null || document!.isRejected;

  JsonMap toJson() => withoutNulls({
    'docType': docType?.wire,
    'label': label,
    'required': required,
    'document': document?.toJson(),
  });
}
