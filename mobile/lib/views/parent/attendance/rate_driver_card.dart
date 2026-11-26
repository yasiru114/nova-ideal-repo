import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/attendance_controller.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/error_text.dart';

/// "Rate the driver's service this month": one to five stars and optional
/// feedback. After sending it turns into a thank-you card.
class RateDriverCard extends StatefulWidget {
  const RateDriverCard({
    super.key,
    required this.driverId,
    required this.driverName,
  });

  final int driverId;
  final String? driverName;

  @override
  State<RateDriverCard> createState() => _RateDriverCardState();
}

class _RateDriverCardState extends State<RateDriverCard> {
  final _feedback = TextEditingController();
  int _stars = 0;
  ApiException? _error;

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final result = await context.read<AttendanceController>().rate(
      driverId: widget.driverId,
      stars: _stars,
      feedback: _feedback.text,
    );
    if (!mounted) return;
    if (result.error != null) setState(() => _error = result.error);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AttendanceController>();
    final name = Fmt.firstName(widget.driverName);
    final driver = name.isEmpty ? context.tr('the driver') : name;
    final dim = Colors.white.withValues(alpha: 0.8);
    final sent = controller.submittedReview;
    if (sent != null) {
      return HeroCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Thanks for your review'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Your {stars}-star rating now counts on {driver}’s '
                'profile. Your child’s name and address are never shown.',
                {'stars': sent.stars, 'driver': driver},
              ),
              style: TextStyle(color: dim, fontSize: 13, height: 1.4),
            ),
          ],
        ),
      );
    }
    final error = _error;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Rate {driver}’s service this month', {
              'driver': driver,
            }),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                _StarButton(
                  star: star,
                  filled: star <= _stars,
                  onTap: () => setState(() => _stars = star),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _feedback,
            maxLines: 2,
            maxLength: 1000,
            style: const TextStyle(color: Colors.white),
            cursorColor: Colors.white,
            decoration: InputDecoration(
              hintText: context.tr('Tell other parents more (optional)'),
              hintStyle: TextStyle(color: dim),
              counterStyle: TextStyle(color: dim),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.1),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.fieldRadius),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.fieldRadius),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.fieldRadius),
                borderSide: const BorderSide(color: Colors.white54),
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 4),
            Text(
              context.errorMessage(error),
              style: const TextStyle(
                color: AppColors.coral,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 8),
          PrimaryButton(
            label: context.tr('Submit review'),
            tone: ButtonTone.accent,
            busy: controller.busy,
            onPressed: _stars == 0 ? null : _submit,
          ),
          if (_stars == 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr('Tap a star to rate.'),
                style: TextStyle(color: dim, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _StarButton extends StatelessWidget {
  const _StarButton({
    required this.star,
    required this.filled,
    required this.onTap,
  });

  final int star;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: filled,
      label: star == 1
          ? context.tr('1 star')
          : context.tr('{n} stars', {'n': star}),
      // Named here as well, so a screen reader can choose the stars.
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: AppSizes.tapTarget,
              height: AppSizes.tapTarget,
              child: Icon(
                filled ? Icons.star_rounded : Icons.star_outline_rounded,
                color: filled ? const Color(0xFFF6C453) : Colors.white,
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
