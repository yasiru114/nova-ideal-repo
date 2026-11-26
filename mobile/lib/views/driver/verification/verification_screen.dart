import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_documents_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/status_chip.dart';
import '../widgets/driver_header.dart';
import 'document_list.dart';

/// What a driver sees until an administrator has approved the account:
///
///  * documents still missing  -> upload them, then "Submit for review";
///  * documents rejected       -> the admin's reason, replace and resend;
///  * under review             -> the list, read only apart from
///                                replacing a file, and "Check again".
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen>
    with LoadOnStart<VerificationScreen> {
  final _scroll = ScrollController();

  @override
  void onStart() => context.read<DriverDocumentsController>().load();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Asks the server again: an administrator may have decided meanwhile.
  Future<void> _refresh() async {
    final profile = context.read<DriverProfileController>();
    await context.read<DriverDocumentsController>().load();
    await profile.refresh();
  }

  Future<void> _submit() async {
    final profile = context.read<DriverProfileController>();
    await submitDocuments(context);
    final sent =
        profile.profile?.verificationStatus == VerificationStatus.underReview;
    if (!mounted || !sent || !_scroll.hasClients) return;
    // "Under review" is the first thing in the list; the driver was most
    // likely looking at the last document.
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<DriverProfileController>().profile;
    final documents = context.watch<DriverDocumentsController>();
    final status = profile?.verificationStatus;
    final underReview = status == VerificationStatus.underReview;
    final rejected = status == VerificationStatus.rejected;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: DriverHeader(),
            ),
            Expanded(
              child: AsyncBody(
                loading: documents.loading,
                loaded: documents.loaded,
                error: documents.error,
                onRetry: _refresh,
                skeleton: const SkeletonList(count: 4, header: true),
                builder: (context) => ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    if (underReview)
                      const _UnderReviewCard()
                    else if (rejected)
                      _RejectedCard(reason: profile?.reviewNote)
                    else
                      _UploadCard(count: documents.requiredCount),
                    const SizedBox(height: 18),
                    SectionHeader(
                      title: context.tr('Required documents · {added} of {total}', {
                        'added': documents.requiredAdded,
                        'total': documents.requiredCount,
                      }),
                    ),
                    const SizedBox(height: 6),
                    const DocumentList(),
                    const SizedBox(height: 4),
                    Text(
                      underReview
                          ? context.tr(
                              'You can still replace a file while the '
                              'review is running.',
                            )
                          : context.tr(
                              'Trips, requests and earnings unlock after '
                              'admin approval.',
                            ),
                      textAlign: TextAlign.center,
                      style: theme.bodySmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    // Help stays in reach while the tabs are locked.
                    Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            Navigator.of(context).pushNamed(Routes.help),
                        icon: const Icon(Icons.support_agent_rounded, size: 18),
                        label: Text(context.tr('Help & support')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !documents.loaded
          ? null
          : BottomBar(
              child: underReview
                  ? SecondaryButton(
                      label: context.tr('Check again'),
                      icon: Icons.refresh_rounded,
                      busy: documents.loading,
                      onPressed: _refresh,
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!documents.canSubmit &&
                            documents.uploading == null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              context.tr(
                                'Add every required document to continue.',
                              ),
                              textAlign: TextAlign.center,
                              style: theme.bodySmall,
                            ),
                          ),
                        PrimaryButton(
                          label: rejected
                              ? context.tr('Send again for review')
                              : context.tr('Submit for review'),
                          busy: documents.busy,
                          onPressed: documents.canSubmit ? _submit : null,
                        ),
                      ],
                    ),
            ),
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined, color: palette.onHero, size: 28),
          const SizedBox(height: 10),
          Text(
            context.tr('Verify your documents'),
            style: theme.titleLarge?.copyWith(color: palette.onHero),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Upload these {n} documents. An admin checks them, usually '
              'within 1 working day.',
              {'n': count},
            ),
            style: theme.bodyMedium?.copyWith(
              color: palette.onHero.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnderReviewCard extends StatelessWidget {
  const _UnderReviewCard();

  @override
  Widget build(BuildContext context) {
    return InfoBanner(
      tone: StatusTone.warning,
      icon: Icons.hourglass_top_rounded,
      title: context.tr('Under review'),
      message: context.tr(
        "Thanks! An admin is checking your documents. We'll notify you.",
      ),
    );
  }
}

class _RejectedCard extends StatelessWidget {
  const _RejectedCard({required this.reason});

  /// The administrator's reason, when one was written.
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final text = (reason ?? '').trim();
    return InfoBanner(
      tone: StatusTone.danger,
      icon: Icons.report_gmailerrorred_rounded,
      title: context.tr('Your documents were not accepted'),
      message: text.isEmpty
          ? context.tr(
              'Check the notes on the documents below, replace those '
              'files and send them again.',
            )
          : context.tr(
              '{reason}\n\nReplace the files below and send them again.',
              {'reason': text},
            ),
    );
  }
}
