import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/controllers/payments_controller.dart';
import 'package:novasys_mobile/controllers/rules_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/payments_api.dart';
import 'package:novasys_mobile/views/common/async_body.dart';
import 'package:novasys_mobile/views/common/fallback_screens.dart';
import 'package:novasys_mobile/views/common/skeleton.dart';
import 'package:novasys_mobile/views/common/state_views.dart';
import 'package:novasys_mobile/views/parent/payments/payments_tab.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';

void main() {
  setUpAll(loadAppFont);

  Future<void> show(WidgetTester tester, Widget child) async {
    usePhone(tester);
    await tester.pumpWidget(inApp(Scaffold(body: child)));
  }

  final retryButton = find.widgetWithText(FilledButton, 'Retry');

  group('ErrorState: what it says for each kind of failure', () {
    testWidgets('no connection', (tester) async {
      await show(
        tester,
        ErrorState(error: const ApiException.noConnection(), onRetry: () {}),
      );
      expect(find.text('No connection'), findsOneWidget);
      expect(
        find.text(
          'We could not reach NovaSys. Check your mobile data or Wi-Fi and '
          'try again.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(retryButton, findsOneWidget);
    });

    testWidgets('timeout', (tester) async {
      await show(
        tester,
        ErrorState(error: const ApiException.timeout(), onRetry: () {}),
      );
      expect(find.text('This is taking too long'), findsOneWidget);
      expect(
        find.text(
          'The server did not answer in time. Your connection may be slow. '
          'Try again.',
        ),
        findsOneWidget,
      );
      expect(retryButton, findsOneWidget);
    });

    testWidgets('server error: the server\'s own message is shown', (
      tester,
    ) async {
      await show(
        tester,
        ErrorState(
          error: ApiException.fromResponse(500, const {
            'status': 500,
            'message': 'Invoices could not be loaded right now.',
          }),
          onRetry: () {},
        ),
      );
      expect(find.text('The server had a problem'), findsOneWidget);
      expect(
        find.text('Invoices could not be loaded right now.'),
        findsOneWidget,
      );
      expect(retryButton, findsOneWidget);
    });

    testWidgets('server error without a message gets the app\'s sentence', (
      tester,
    ) async {
      await show(
        tester,
        ErrorState(error: ApiException.fromResponse(503, null), onRetry: () {}),
      );
      expect(find.text('The server had a problem'), findsOneWidget);
      expect(
        find.text('Something went wrong on our side. Try again in a moment.'),
        findsOneWidget,
      );
    });

    testWidgets('not found', (tester) async {
      await show(
        tester,
        ErrorState(error: ApiException.fromResponse(404, null), onRetry: null),
      );
      expect(find.text('Not found'), findsOneWidget);
      // Trying again cannot bring a removed record back.
      expect(retryButton, findsNothing);
    });

    testWidgets('not allowed (403) with the server\'s reason', (tester) async {
      await show(
        tester,
        ErrorState(
          error: ApiException.fromResponse(403, const {
            'message': 'This child is not on your account.',
          }),
          onRetry: () {},
        ),
      );
      expect(find.text('Not allowed'), findsOneWidget);
      expect(find.text('This child is not on your account.'), findsOneWidget);
    });
  });

  group('ErrorState: Retry', () {
    testWidgets('pressing Retry calls the reload once per press', (
      tester,
    ) async {
      var retries = 0;
      await show(
        tester,
        ErrorState(
          error: const ApiException.noConnection(),
          onRetry: () => retries++,
        ),
      );

      await tester.tap(retryButton);
      expect(retries, 1);
      await tester.tap(retryButton);
      expect(retries, 2);
    });

    testWidgets('while retrying the button is busy and cannot be pressed', (
      tester,
    ) async {
      var retries = 0;
      await show(
        tester,
        ErrorState(
          error: const ApiException.noConnection(),
          onRetry: () => retries++,
          retrying: true,
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      expect(retries, 0);
    });

    testWidgets('a second action can be offered under Retry', (tester) async {
      var opened = false;
      await show(
        tester,
        ErrorState(
          error: const ApiException.noConnection(),
          onRetry: () {},
          secondaryLabel: 'Server settings',
          onSecondary: () => opened = true,
        ),
      );
      await tester.tap(find.text('Server settings'));
      expect(opened, isTrue);
    });
  });

  group('AsyncBody: the four situations of a data screen', () {
    Widget body({
      bool loading = false,
      bool loaded = false,
      ApiException? error,
      bool isEmpty = false,
      Future<void> Function()? onRetry,
    }) => AsyncBody(
      loading: loading,
      loaded: loaded,
      error: error,
      onRetry: onRetry ?? () async {},
      isEmpty: isEmpty,
      empty: const EmptyState(icon: Icons.inbox_outlined, title: 'Nothing yet'),
      builder: (_) => ListView(children: const [Text('The data')]),
    );

    testWidgets('loading for the first time: placeholders', (tester) async {
      await show(tester, body(loading: true));
      expect(find.byType(SkeletonList), findsOneWidget);
      expect(find.text('The data'), findsNothing);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('first load failed: the error with Retry', (tester) async {
      var retries = 0;
      await show(
        tester,
        body(
          error: const ApiException.timeout(),
          onRetry: () async => retries++,
        ),
      );
      expect(find.text('This is taking too long'), findsOneWidget);
      await tester.tap(retryButton);
      expect(retries, 1);
    });

    testWidgets('loaded but empty: the empty state', (tester) async {
      await show(tester, body(loaded: true, isEmpty: true));
      expect(find.text('Nothing yet'), findsOneWidget);
      expect(find.text('The data'), findsNothing);
    });

    testWidgets('loaded: the data', (tester) async {
      await show(tester, body(loaded: true));
      expect(find.text('The data'), findsOneWidget);
      expect(find.byType(RefreshFailedStrip), findsNothing);
    });

    testWidgets('a failed refresh keeps the data and says so', (tester) async {
      var retries = 0;
      await show(
        tester,
        body(
          loaded: true,
          error: const ApiException.noConnection(),
          onRetry: () async => retries++,
        ),
      );
      expect(find.text('The data'), findsOneWidget);
      expect(
        find.text('Could not refresh. Showing the last loaded information.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });

    testWidgets('pulling down reloads', (tester) async {
      var retries = 0;
      await show(tester, body(loaded: true, onRetry: () async => retries++));
      await tester.fling(find.text('The data'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(retries, 1);
    });
  });

  group('a real screen: the Payments tab', () {
    late FakeApi api;
    late PaymentsController payments;
    late RulesController rules;

    setUp(() {
      api = FakeApi();
      payments = PaymentsController(PaymentsApi(api.client));
      rules = RulesController(CommonApi(api.client));
    });

    tearDown(() {
      payments.dispose();
      rules.dispose();
    });

    Future<void> openPayments(WidgetTester tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        inApp(
          const Scaffold(body: PaymentsTab()),
          providers: [
            ChangeNotifierProvider.value(value: payments),
            ChangeNotifierProvider.value(value: rules),
          ],
        ),
      );
    }

    testWidgets('offline: full-screen "No connection"; Retry loads the '
        'invoices once the connection is back', (tester) async {
      api
        ..offline('GET', '/api/parent/invoices')
        ..offline('GET', '/api/parent/payments');
      await openPayments(tester);
      await payments.load();
      await tester.pump();

      expect(find.text('No connection'), findsOneWidget);
      expect(find.textContaining('INV-202611-00001'), findsNothing);

      api
        ..fixture('GET', '/api/parent/invoices', 'invoices')
        ..fixture('GET', '/api/parent/payments', 'payments');
      await tester.tap(retryButton);
      await tester.pump();
      await tester.pump();

      expect(find.text('No connection'), findsNothing);
      expect(find.textContaining('INV-202611-00001'), findsOneWidget);
      expect(find.text('Payment history'), findsOneWidget);
    });

    testWidgets('server error: the server\'s message with Retry', (
      tester,
    ) async {
      api
        ..fail('GET', '/api/parent/invoices', 500, 'Billing is being updated.')
        ..fixture('GET', '/api/parent/payments', 'payments');
      await openPayments(tester);
      await payments.load();
      await tester.pump();

      expect(find.text('The server had a problem'), findsOneWidget);
      expect(find.text('Billing is being updated.'), findsOneWidget);
      expect(retryButton, findsOneWidget);
    });

    testWidgets('nothing to show: the empty state, not a blank screen', (
      tester,
    ) async {
      api
        ..reply('GET', '/api/parent/invoices', const <Object>[])
        ..reply('GET', '/api/parent/payments', const <Object>[]);
      await openPayments(tester);
      await payments.load();
      await tester.pump();

      expect(find.text('No invoices yet'), findsOneWidget);
      expect(retryButton, findsNothing);
    });
  });

  group('fallback screens', () {
    testWidgets('NotFoundScreen explains and offers a way back', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(inApp(const NotFoundScreen()));
      expect(find.text('We could not find that'), findsOneWidget);
      expect(
        find.text('This page or record does not exist any more.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Back to home'), findsOneWidget);
    });

    testWidgets('SomethingWentWrongScreen offers Go back and Back to home', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(inApp(const SomethingWentWrongScreen()));
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Go back'), findsOneWidget);
      expect(find.text('Back to home'), findsOneWidget);
    });

    testWidgets('BrokenWidgetNotice needs nothing from the app around it', (
      tester,
    ) async {
      // No MaterialApp, no theme, no language: it must still draw.
      await tester.pumpWidget(const BrokenWidgetNotice());
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
