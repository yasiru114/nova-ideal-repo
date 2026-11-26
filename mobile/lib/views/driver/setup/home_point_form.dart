import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../models/driver_profile.dart';
import '../../../models/geo_point.dart';
import '../../common/app_map.dart';
import '../../common/app_text_field.dart';
import '../../common/buttons.dart';
import 'form_frame.dart';

/// "Your home point": where the van starts each morning. Routes and
/// distances are worked out from here.
class HomePointForm extends StatefulWidget {
  const HomePointForm({
    super.key,
    required this.submitLabel,
    required this.onSaved,
    this.onBack,
  });

  final String submitLabel;
  final VoidCallback onSaved;
  final VoidCallback? onBack;

  @override
  State<HomePointForm> createState() => _HomePointFormState();
}

class _HomePointFormState extends State<HomePointForm>
    with ServerErrors<HomePointForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _address;
  final AppMapController _map = AppMapController();
  GeoPoint? _point;
  bool _pointMissing = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<DriverProfileController>().profile;
    _address = TextEditingController(text: profile?.homeAddress ?? '');
    _point = profile?.homePoint;
  }

  @override
  void dispose() {
    _address.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _choosePoint() async {
    final chosen = await Navigator.of(context).pushNamed(
      Routes.pickLocation,
      arguments: PickLocationArgs(
        initial: _point,
        purpose: PickLocationPurpose.driverHome,
      ),
    );
    if (chosen is! GeoPoint || !mounted) return;
    setState(() {
      _point = chosen;
      _pointMissing = false;
    });
    _map.moveTo(chosen, zoom: 16);
  }

  Future<void> _save() async {
    clearServerErrors();
    final fieldsOk = _form.currentState?.validate() ?? false;
    if (_point == null) setState(() => _pointMissing = true);
    if (!fieldsOk || _point == null) return;
    final result = await context.read<DriverProfileController>().saveProfile(
      DriverProfileInput(homeAddress: _address.text, homePoint: _point),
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
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final point = _point;
    final pointError = _pointMissing
        ? context.tr('Choose your home point on the map')
        : fieldError('homeLatitude') ?? fieldError('homeLongitude');
    return Form(
      key: _form,
      child: FormFrame(
        submitLabel: widget.submitLabel,
        onSubmit: _save,
        onBack: widget.onBack,
        busy: busy,
        error: formError,
        children: [
          Text(
            context.tr(
              'Your morning route starts at your home and the afternoon '
              'route ends there. Parents never see this address.',
            ),
            style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSizes.cardRadius),
            child: SizedBox(
              height: 190,
              child: point == null
                  ? Material(
                      color: palette.neutralSoft,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_location_alt_outlined,
                              size: 36,
                              color: palette.textSecondary,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.tr('No point chosen yet'),
                              style: theme.bodyMedium?.copyWith(
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : AppMap(
                      controller: _map,
                      center: point,
                      zoom: 16,
                      interactive: false,
                      pins: [
                        MapPin(
                          point: point,
                          kind: MapPinKind.home,
                          label: context.tr('Your home point'),
                        ),
                      ],
                      semanticLabel: context.tr(
                        'Map showing your home point.',
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: point == null
                ? context.tr('Choose on map')
                : context.tr('Move the point'),
            icon: Icons.map_outlined,
            onPressed: _choosePoint,
          ),
          if (pointError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                pointError,
                style: theme.bodySmall?.copyWith(
                  color: palette.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 16),
          AppTextField(
            label: context.tr('Home address'),
            controller: _address,
            hint: context.tr('House number, street, town'),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            maxLines: 2,
            validator: (value) =>
                Validators.required(value, 'Enter your home address'),
            errorText: fieldError('homeAddress'),
            onChanged: (_) => clearFieldError('homeAddress'),
          ),
        ],
      ),
    );
  }
}
