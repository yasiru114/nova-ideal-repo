import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/core/text/app_text.dart';

void main() {
  group('fillIn: a sentence with its values', () {
    test('a sentence without values is returned as it is', () {
      expect(fillIn('Mark absent', const {}), 'Mark absent');
    });

    test('each value takes the place of its name', () {
      expect(
        fillIn('In {distance}, turn right onto {road}', const {
          'distance': '300 m',
          'road': 'Nawala Road',
        }),
        'In 300 m, turn right onto Nawala Road',
      );
    });

    test('a value used twice is filled in twice, numbers included', () {
      expect(
        fillIn('{count} of {total} on board, {count} to go', const {
          'count': 2,
          'total': 4,
        }),
        '2 of 4 on board, 2 to go',
      );
    });

    test('a missing value leaves nothing behind, never the word "null"', () {
      expect(fillIn('Hi {name}', const {'name': null}), 'Hi ');
    });

    test('a name that was not given stays visible, so the mistake shows', () {
      expect(fillIn('Hi {name}', const {}), 'Hi {name}');
    });
  });

  testWidgets('context.tr writes the same sentence on a screen', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) =>
              Text(context.tr('Hand over {name}', {'name': 'Thisal'})),
        ),
      ),
    );
    expect(find.text('Hand over Thisal'), findsOneWidget);
  });
}
