import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_documents_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver_document.dart';
import '../../../models/enums.dart';
import '../../common/app_card.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';

/// Lets the driver choose a file for [type] and uploads it, then says how
/// it went. A file that is too large or of the wrong type is refused here
/// on the device; if the server still refuses, its message is shown.
Future<void> uploadDocument(BuildContext context, DocumentType type) async {
  final outcome = await context.read<DriverDocumentsController>().upload(type);
  if (!context.mounted || outcome.cancelled) return;
  final problem = outcome.problem;
  final error = outcome.error;
  if (problem != null) {
    final name = outcome.fileName ?? '';
    final (String title, String message) = switch (problem) {
      UploadProblem.tooLarge => (
        context.tr('This file is too large'),
        context.tr(
          '{name} is larger than 5 MB. Choose a smaller file, or take '
          'the photo at a lower quality.',
          {'name': name},
        ),
      ),
      UploadProblem.wrongType => (
        context.tr('This file type is not accepted'),
        context.tr(
          '{name} is not a PDF, JPG or PNG file. Choose a photo or a '
          'PDF of the document.',
          {'name': name},
        ),
      ),
      UploadProblem.empty => (
        context.tr('This file is empty'),
        context.tr('{name} has no content. Choose the file again.', {
          'name': name,
        }),
      ),
    };
    await messageDialog(context, title: title, message: message);
  } else if (error != null) {
    await messageDialog(
      context,
      title: context.tr('The document was not uploaded'),
      message: context.errorMessage(error),
    );
  } else {
    showSuccessSnack(context, context.tr('Document added'));
  }
}

/// Sends the documents to an administrator and shows the server's reason
/// when it refuses (for example a required document is still missing).
Future<void> submitDocuments(BuildContext context) async {
  final result = await context.read<DriverDocumentsController>().submit();
  if (!context.mounted) return;
  final error = result.error;
  if (error != null) {
    await messageDialog(
      context,
      title: context.tr('Not sent for review'),
      message: context.errorMessage(error),
    );
  } else if (result.ok) {
    showSuccessSnack(context, context.tr('Sent for review'));
  }
}

/// One card per kind of document: whether it is added, what the
/// administrator decided, and the button to add or replace the file.
class DocumentList extends StatelessWidget {
  const DocumentList({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverDocumentsController>();
    return Column(
      children: [
        for (final slot in controller.slots)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _DocumentCard(
              slot: slot,
              uploading: controller.uploading == slot.docType,
              // One upload at a time.
              enabled: controller.uploading == null && !controller.busy,
            ),
          ),
      ],
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.slot,
    required this.uploading,
    required this.enabled,
  });

  final DocumentSlot slot;
  final bool uploading;
  final bool enabled;

  static StatusTone _tone(DocumentStatus? status) => switch (status) {
    DocumentStatus.approved => StatusTone.success,
    DocumentStatus.rejected => StatusTone.danger,
    DocumentStatus.pending => StatusTone.info,
    null => StatusTone.neutral,
  };

  static IconData _icon(DocumentStatus? status) => switch (status) {
    DocumentStatus.approved => Icons.verified_rounded,
    DocumentStatus.rejected => Icons.close_rounded,
    DocumentStatus.pending => Icons.check_rounded,
    null => Icons.remove_rounded,
  };

  static String _size(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).ceil()} KB';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final type = slot.docType;
    final document = slot.document;
    final note = (document?.reviewNote ?? '').trim();
    final title = slot.label ?? context.tr('Document');
    final fileLine = document == null
        ? context.tr(Labels.documentHint(type))
        : [
            if ((document.fileName ?? '').isNotEmpty) document.fileName!,
            if (document.sizeBytes != null) _size(document.sizeBytes!),
          ].join(' · ');
    return AppCard(
      borderColor: document?.isRejected ?? false ? palette.danger : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.description_outlined,
                  color: palette.onSoft,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.required
                          ? title
                          : '$title ${context.tr('(optional)')}',
                      style: theme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(fileLine, style: theme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (document != null)
                // At most a third of the screen: in large text the status
                // wraps inside the chip and the document's name keeps
                // its room.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width / 3,
                  ),
                  child: StatusChip(
                    label: context.tr(Labels.documentStatus(document.status)),
                    tone: _tone(document.status),
                    icon: _icon(document.status),
                  ),
                ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            InfoBanner(
              tone: document?.isRejected ?? false
                  ? StatusTone.danger
                  : StatusTone.neutral,
              title: context.tr('Note from the admin'),
              message: note,
            ),
          ],
          if (type != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: _UploadButton(
                label: document == null
                    ? context.tr('Upload')
                    : context.tr('Replace file'),
                filled: slot.needsNewFile,
                busy: uploading,
                onPressed: enabled ? () => uploadDocument(context, type) : null,
                semanticLabel: document == null
                    ? context.tr('Upload {document}', {'document': title})
                    : context.tr('Replace {document}', {'document': title}),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Upload" (filled, when a file is needed) or "Replace file" (quiet).
class _UploadButton extends StatelessWidget {
  const _UploadButton({
    required this.label,
    required this.filled,
    required this.busy,
    required this.onPressed,
    required this.semanticLabel,
  });

  final String label;
  final bool filled;
  final bool busy;
  final VoidCallback? onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final child = busy
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: filled ? Colors.white : palette.link,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(context.tr('Uploading…'))),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.upload_file_rounded, size: 18),
              const SizedBox(width: 6),
              Flexible(child: Text(label)),
            ],
          );
    const size = Size(0, 48);
    return Semantics(
      button: true,
      enabled: onPressed != null && !busy,
      label: semanticLabel,
      // Named here as well, so a screen reader can press the button.
      onTap: busy ? null : onPressed,
      excludeSemantics: true,
      child: filled
          ? FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                minimumSize: size,
                backgroundColor: palette.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: busy
                    ? palette.primary.withValues(alpha: 0.7)
                    : null,
                disabledForegroundColor: busy ? Colors.white : null,
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: child,
            )
          : TextButton(
              onPressed: busy ? null : onPressed,
              style: TextButton.styleFrom(
                minimumSize: size,
                foregroundColor: palette.link,
              ),
              child: child,
            ),
    );
  }
}
