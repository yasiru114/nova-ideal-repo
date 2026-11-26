import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../common/app_top_bar.dart';
import '../../common/choices.dart';
import '../../common/dialogs.dart';
import '../setup/home_point_form.dart';
import '../setup/price_form.dart';
import '../setup/schools_form.dart';

enum _Section { price, schools, home }

/// Account > Price & route: the price per km, the schools and pickup
/// areas, and the home point. Each part is the same form as its setup
/// step and is saved on its own.
class PriceRouteScreen extends StatefulWidget {
  const PriceRouteScreen({super.key});

  @override
  State<PriceRouteScreen> createState() => _PriceRouteScreenState();
}

class _PriceRouteScreenState extends State<PriceRouteScreen> {
  static const _labels = {
    _Section.price: 'Price',
    _Section.schools: 'Schools',
    _Section.home: 'Home point',
  };

  _Section _section = _Section.price;

  void _saved() => showSuccessSnack(context, context.tr('Saved'));

  @override
  Widget build(BuildContext context) {
    final save = context.tr('Save');
    return AppPage(
      title: context.tr('Price & route'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: SegmentedTabs<_Section>(
              values: _Section.values,
              selected: _section,
              labelOf: (section) => context.tr(_labels[section]!),
              onChanged: (section) => setState(() => _section = section),
            ),
          ),
          Expanded(
            // The key gives each part its own state.
            child: KeyedSubtree(
              key: ValueKey(_section),
              child: switch (_section) {
                _Section.price => PriceForm(submitLabel: save, onSaved: _saved),
                _Section.schools => SchoolsForm(
                  submitLabel: save,
                  onSaved: _saved,
                ),
                _Section.home => HomePointForm(
                  submitLabel: save,
                  onSaved: _saved,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}
