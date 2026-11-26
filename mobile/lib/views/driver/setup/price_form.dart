import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/rules_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver_profile.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import '../../common/status_chip.dart';
import 'form_frame.dart';

/// "Your price": the monthly price for one kilometre between a child's
/// home and school, with worked examples of what parents will pay.
class PriceForm extends StatefulWidget {
  const PriceForm({
    super.key,
    required this.submitLabel,
    required this.onSaved,
    this.onBack,
  });

  final String submitLabel;
  final VoidCallback onSaved;
  final VoidCallback? onBack;

  @override
  State<PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<PriceForm> with ServerErrors<PriceForm> {
  /// The distances of the worked examples, in kilometres.
  static const List<int> _exampleDistances = [3, 6, 9];

  final _form = GlobalKey<FormState>();
  late final TextEditingController _price;

  @override
  void initState() {
    super.initState();
    final price = context.read<DriverProfileController>().profile?.pricePerKm;
    _price = TextEditingController(
      text: price == null || price <= 0
          ? ''
          : price.toStringAsFixed(price == price.roundToDouble() ? 0 : 2),
    );
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_price.text.trim());

  static String? _check(String? value) {
    final price = double.tryParse((value ?? '').trim());
    if (price == null) return 'Enter your price per km';
    if (price <= 0) return 'The price must be more than zero';
    return null;
  }

  Future<void> _save() async {
    clearServerErrors();
    if (!(_form.currentState?.validate() ?? false)) return;
    final result = await context.read<DriverProfileController>().saveProfile(
      DriverProfileInput(pricePerKm: _value),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
    } else if (result.ok) {
      widget.onSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<DriverProfileController>().busy;
    final oneWayFactor = context.watch<RulesController>().rules.oneWayFactor;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final price = _value;
    return Form(
      key: _form,
      child: FormFrame(
        submitLabel: widget.submitLabel,
        onSubmit: _save,
        onBack: widget.onBack,
        busy: busy,
        error: formError,
        children: [
          AppTextField(
            label: context.tr('Your price per km (home to school, monthly)'),
            controller: _price,
            hint: '1200',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              LengthLimitingTextInputFormatter(8),
            ],
            prefixIcon: Icons.payments_outlined,
            suffix: const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Align(
                widthFactor: 1,
                alignment: Alignment.centerRight,
                child: Text('LKR'),
              ),
            ),
            validator: _check,
            errorText: fieldError('pricePerKm'),
            onChanged: (_) {
              clearFieldError('pricePerKm');
              // The examples below follow the typed price.
              setState(() {});
            },
          ),
          const SizedBox(height: 16),
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('What parents will see').toUpperCase(),
                  style: theme.labelMedium?.copyWith(
                    color: palette.onHero.withValues(alpha: 0.8),
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                for (final km in _exampleDistances)
                  Container(
                    // Full width, so the amount sits at the right edge.
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    // A Wrap: with large text the amount moves under
                    // the distance instead of off the card.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(
                          context.tr('{km} km from school', {'km': km}),
                          style: theme.bodyLarge?.copyWith(
                            color: palette.onHero,
                          ),
                        ),
                        Text(
                          price == null || price <= 0
                              ? '—'
                              : context.tr('{amount} / month', {
                                  'amount': Fmt.moneyShort(price * km),
                                }),
                          style: theme.titleMedium?.copyWith(
                            color: palette.onHero,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Morning or afternoon only: {percent}% of the full fee.',
                    {'percent': (oneWayFactor * 100).round()},
                  ),
                  style: theme.bodySmall?.copyWith(
                    color: palette.onHero.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          InfoBanner(
            tone: StatusTone.neutral,
            message: context.tr(
              'The fee is your price times the distance from the child\'s '
              'pickup point to the school (at least 1 km). NovaSys keeps a '
              'small service fee from each payment; My payouts shows it.',
            ),
          ),
        ],
      ),
    );
  }
}
