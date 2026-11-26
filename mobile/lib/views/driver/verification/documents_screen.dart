import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_documents_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/status_chip.dart';
import 'document_list.dart';

/// The colour used for each verification status.
StatusTone verificationTone(VerificationStatus? status) => switch (status) {
  VerificationStatus.approved => StatusTone.success,
  VerificationStatus.underReview => StatusTone.warning,
  VerificationStatus.rejected => StatusTone.danger,
  VerificationStatus.pendingDocuments || null => StatusTone.neutral,
};

/// Account > Documents: every document with its status, and a way to
/// replace one (a renewed licence, the insurance for the new year).
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen>
    with LoadOnStart<DocumentsScreen> {
  @override
  void onStart() => _refresh();

  Future<void> _refresh() async {
    final profile = context.read<DriverProfileController>();
    await context.read<DriverDocumentsController>().load();
    await profile.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final documents = context.watch<DriverDocumentsController>();
    final status = context
        .watch<DriverProfileController>()
        .profile
        ?.verificationStatus;
    // Only a driver who has not been approved yet sends for review.
    final canSubmit =
        status == VerificationStatus.pendingDocuments ||
        status == VerificationStatus.rejected;
    return AppPage(
      title: context.tr('Documents'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          // At most a third of the screen; the title keeps the rest.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width / 3,
            ),
            child: StatusChip(
              label: context.tr(Labels.verification(status)),
              tone: verificationTone(status),
            ),
          ),
        ),
      ],
      bottomBar: canSubmit && documents.loaded
          ? PrimaryButton(
              label: context.tr('Submit for review'),
              busy: documents.busy,
              onPressed: documents.canSubmit
                  ? () => submitDocuments(context)
                  : null,
            )
          : null,
      body: AsyncBody(
        loading: documents.loading,
        loaded: documents.loaded,
        error: documents.error,
        onRetry: _refresh,
        skeleton: const SkeletonList(count: 4),
        builder: (context) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            InfoBanner(
              tone: StatusTone.info,
              message: context.tr(
                'PDF, JPG or PNG, up to 5 MB each. A file you replace is '
                'checked by an admin again.',
              ),
            ),
            const SizedBox(height: 12),
            const DocumentList(),
          ],
        ),
      ),
    );
  }
}
