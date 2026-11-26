import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/core/formatters/formatters.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/auth/welcome_screen.dart';
import 'package:novasys_mobile/views/common/call_button.dart';
import 'package:novasys_mobile/views/driver/account/bank_screen.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/driver/leave/leave_screen.dart';
import 'package:novasys_mobile/views/driver/leave/leave_status_screen.dart';
import 'package:novasys_mobile/views/driver/ratings/ratings_screen.dart';
import 'package:novasys_mobile/views/driver/setup/setup_screen.dart';
import 'package:novasys_mobile/views/driver/students/route_screen.dart';
import 'package:novasys_mobile/views/driver/students/students_screen.dart';
import 'package:novasys_mobile/views/driver/today/today_tab.dart';
import 'package:novasys_mobile/views/driver/verification/verification_screen.dart';
import 'package:novasys_mobile/views/driver/widgets/route_overview.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// The driver's screens outside a running trip, in the whole app:
/// documents, requests, payments, "I can't drive", the account and the
/// setup steps. The fake server answers with the captured demo accounts.
void main() {
  late MemoryTokenStorage tokens;
  late FakeRealtime realtime;
  late FakeLauncher launcher;
  late FakeFilePicker picker;

  setUpAll(loadAppFont);

  setUp(() {
    tokens = MemoryTokenStorage()..token = 'saved.token';
    realtime = FakeRealtime();
    launcher = FakeLauncher();
    picker = FakeFilePicker();
  });

  Future<void> startApp(WidgetTester tester, FakeApi api) async {
    usePhone(tester);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: tokens,
          realtime: realtime,
          launcher: launcher,
          filePicker: picker,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  /// Scrolls the list on screen down ([up]: back up) until [target] is in
  /// view. Fails when it is not in the list.
  Future<void> reveal(
    WidgetTester tester,
    Finder target, {
    bool up = false,
  }) async {
    await tester.scrollUntilVisible(
      target,
      up ? -150 : 150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// What a screen reader says somewhere on screen. Labels that sit side
  /// by side are read as one run, so [text] may be a part of it.
  Finder said(String text) =>
      find.bySemanticsLabel(RegExp(RegExp.escape(text)));

  Future<void> revealAndTap(WidgetTester tester, Finder target) async {
    await reveal(tester, target);
    await tester.tap(target);
    await settle(tester);
  }

  Future<void> closeDialog(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await settle(tester);
  }

  /// True when a screen reader can press the widget [finder] finds.
  bool pressable(WidgetTester tester, Finder finder) => tester
      .getSemantics(finder)
      .getSemanticsData()
      .hasAction(SemanticsAction.tap);

  group('verification documents', () {
    const uploadPath = '/api/driver/documents';
    const submitPath = '/api/driver/documents/submit';

    FakeApi server({String documents = 'driver_documents_incomplete'}) =>
        demoDriverServer(
          profile: 'driver_profile_no_documents',
          documents: documents,
        );

    Finder uploadButton(String document) =>
        find.bySemanticsLabel('Upload $document');

    testWidgets('a file over 5 MB is refused on the phone, before anything '
        'is sent', (tester) async {
      final api = server();
      await startApp(tester, api);
      picker.choose('police-report.pdf', size: 6 * 1024 * 1024);

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('This file is too large'), findsOneWidget);
      expect(
        find.text(
          'police-report.pdf is larger than 5 MB. Choose a smaller file, '
          'or take the photo at a lower quality.',
        ),
        findsOneWidget,
      );
      // Not even read into memory, and nothing went to the server.
      expect(picker.filesRead, 0);
      expect(api.callsTo('POST', uploadPath), isEmpty);
      // The chooser only offered the accepted kinds of file.
      expect(picker.opened.single, AppConfig.documentExtensions);

      await closeDialog(tester);
      await reveal(tester, find.text('Required documents · 2 of 4'), up: true);
    });

    testWidgets('a file of the wrong type is refused on the phone', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);
      picker.choose('police-report.docx');

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('This file type is not accepted'), findsOneWidget);
      expect(
        find.text(
          'police-report.docx is not a PDF, JPG or PNG file. Choose a '
          'photo or a PDF of the document.',
        ),
        findsOneWidget,
      );
      expect(api.callsTo('POST', uploadPath), isEmpty);
    });

    testWidgets('an empty file is refused on the phone', (tester) async {
      final api = server();
      await startApp(tester, api);
      picker.choose('scan.png', size: 0);

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('This file is empty'), findsOneWidget);
      expect(api.callsTo('POST', uploadPath), isEmpty);
    });

    testWidgets('closing the file chooser changes nothing', (tester) async {
      final api = server();
      await startApp(tester, api);
      picker.next = null;

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.byType(AlertDialog), findsNothing);
      expect(api.callsTo('POST', uploadPath), isEmpty);
      await reveal(tester, find.text('Required documents · 2 of 4'), up: true);
    });

    testWidgets('the server still refuses the file: its own message is '
        'shown', (tester) async {
      final api = server();
      await startApp(tester, api);
      // What the server answered to a file over its limit (captured).
      final refusal = fixtureMap('live_error_upload_too_large');
      api.fail(
        'POST',
        uploadPath,
        refusal['status'] as int,
        refusal['message'] as String,
      );
      picker.choose('police-report.pdf');

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('The document was not uploaded'), findsOneWidget);
      expect(
        find.text('The file is too large. The limit is 5 MB.'),
        findsOneWidget,
      );
      await closeDialog(tester);
      // Still missing, and the button is still there to try again.
      expect(uploadButton('Police clearance report'), findsOneWidget);
      await reveal(tester, find.text('Required documents · 2 of 4'), up: true);
    });

    testWidgets('the server refuses the kind of file: its own message', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);
      final refusal = fixtureMap('live_error_upload_wrong_type');
      api.fail(
        'POST',
        uploadPath,
        refusal['status'] as int,
        refusal['message'] as String,
      );
      // A text file renamed to .pdf passes the check on the phone.
      picker.choose('renamed.pdf');

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('The document was not uploaded'), findsOneWidget);
      expect(
        find.text('Only PDF, JPG and PNG files are accepted'),
        findsOneWidget,
      );
    });

    testWidgets('no connection while uploading: said so, nothing is lost', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);
      api.offline('POST', uploadPath);
      picker.choose('police-report.pdf');

      await revealAndTap(tester, uploadButton('Police clearance report'));

      expect(find.text('The document was not uploaded'), findsOneWidget);
      expect(
        find.text(
          'We could not reach NovaSys. Check your mobile data or Wi-Fi '
          'and try again.',
        ),
        findsOneWidget,
      );
      await closeDialog(tester);
      await reveal(tester, find.text('Required documents · 2 of 4'), up: true);
    });

    testWidgets('uploading the missing documents, then "Submit for '
        'review" leads to the waiting screen', (tester) async {
      final api = server();
      await startApp(tester, api);
      picker.choose('police-report.pdf');

      // A screen reader can press the button, and hears which document.
      await reveal(tester, uploadButton('Police clearance report'));
      expect(pressable(tester, uploadButton('Police clearance report')), isTrue);
      await tester.tap(uploadButton('Police clearance report'));
      await settle(tester);

      final sent = api.callsTo('POST', uploadPath).single;
      expect(sent.contentType, startsWith('multipart/form-data'));
      expect(sent.text, contains('POLICE_CLEARANCE'));
      expect(sent.text, contains('filename="police-report.pdf"'));
      expect(find.text('Document added'), findsOneWidget);
      // The fake server answers with a list that has every required file.
      await reveal(tester, find.text('Required documents · 4 of 4'), up: true);
      expect(
        find.text('Add every required document to continue.'),
        findsNothing,
      );

      // The driver is at the end of the list when sending it.
      await reveal(tester, find.text('Help & support'));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit for review'));
      await settle(tester);

      expect(api.callsTo('POST', submitPath), hasLength(1));
      expect(find.text('Sent for review'), findsOneWidget);
      expect(find.byType(VerificationScreen), findsOneWidget);
      // The list goes back to its top, where the new state is explained.
      expect(find.text('Under review'), findsOneWidget);
      expect(
        find.text(
          "Thanks! An admin is checking your documents. We'll notify you.",
        ),
        findsOneWidget,
      );
      expect(find.text('Check again'), findsOneWidget);
      expect(find.text('Submit for review'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('the server refuses the review: its reason is shown', (
      tester,
    ) async {
      final api = server(documents: 'live_documents_uploaded');
      await startApp(tester, api);
      final refusal = fixtureMap('live_error_submit_incomplete');
      api.fail(
        'POST',
        submitPath,
        refusal['status'] as int,
        refusal['message'] as String,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Submit for review'));
      await settle(tester);

      expect(find.text('Not sent for review'), findsOneWidget);
      expect(
        find.text(
          'Upload these documents first: Driving licence, National ID '
          '(NIC), Police clearance report, Vehicle registration (CR).',
        ),
        findsOneWidget,
      );
      await closeDialog(tester);
      expect(find.text('Submit for review'), findsOneWidget);
    });

    testWidgets('a rejected document shows the admin\'s note and is '
        'replaced', (tester) async {
      // HAND-WRITTEN: no demo document is rejected and the live test may
      // not reject one. The status and the note follow docs/API.md; the
      // rest is the captured list.
      final slots = [
        for (final slot in fixtureList('driver_documents_incomplete'))
          Map<String, dynamic>.of((slot as Map).cast<String, dynamic>()),
      ];
      slots.first['document'] = {
        ...(slots.first['document'] as Map).cast<String, dynamic>(),
        'status': 'REJECTED',
        'reviewNote': 'The photo is blurred. Please scan it again.',
      };
      final api = server()
        ..reply('GET', '/api/driver/documents', slots)
        ..reply(
          'GET',
          '/api/driver/profile',
          fixtureWith('driver_profile_no_documents', {
            'verificationStatus': 'REJECTED',
          }),
        );
      await startApp(tester, api);

      expect(find.text('Your documents were not accepted'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);
      expect(find.text('Note from the admin'), findsOneWidget);
      expect(
        find.text('The photo is blurred. Please scan it again.'),
        findsOneWidget,
      );

      picker.choose('licence-scan.jpg');
      await revealAndTap(tester, find.bySemanticsLabel('Replace Driving licence'));

      final sent = api.callsTo('POST', uploadPath).single;
      expect(sent.text, contains('DRIVING_LICENCE'));
      expect(sent.text, contains('filename="licence-scan.jpg"'));
      expect(find.text('Document added'), findsOneWidget);
      // The new file waits for the admin again.
      expect(find.text('Rejected'), findsNothing);
      expect(find.text('Send again for review'), findsOneWidget);
    });
  });

  group('requests', () {
    const approvePath = '/api/driver/requests/1/approve';
    const rejectPath = '/api/driver/requests/1/reject';

    /// The demo driver's requests kept the way the server keeps them:
    /// answering one takes it out of the waiting list, and an approval
    /// uses a seat on both trips.
    FakeApi server() {
      var state = fixtureMap('driver_requests');
      Map<String, dynamic> first() =>
          ((state['requests'] as List).first as Map).cast<String, dynamic>();
      return demoDriverServer()
        ..handle('GET', '/api/driver/requests', (_) => FakeReply.ok(state))
        ..handle('POST', approvePath, (call) {
          final answered = {
            ...first(),
            'status': 'APPROVED',
            'decidedAt': '2026-11-25T01:00:00Z',
          };
          state = {
            'seats': {'capacity': 14, 'morningUsed': 5, 'afternoonUsed': 4},
            'requests': [answered],
          };
          return FakeReply.ok(answered);
        })
        ..handle('POST', rejectPath, (call) {
          final answered = {
            ...first(),
            'status': 'REJECTED',
            'decisionNote': call.json['note'],
            'decidedAt': '2026-11-25T01:00:00Z',
          };
          state = {...state, 'requests': [answered]};
          return FakeReply.ok(answered);
        });
    }

    testWidgets('the seats in use and the request that waits', (tester) async {
      final api = server();
      await startApp(tester, api);

      await openTab(tester, 'Requests');

      expect(find.text('Transport requests'), findsOneWidget);
      expect(find.text('Seats reserved · Toyota HiAce (14)'), findsOneWidget);
      expect(said('Morning: 4 of 14'), findsOneWidget);
      expect(said('Afternoon: 3 of 14'), findsOneWidget);
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
      expect(find.text('Amaya Silva'), findsOneWidget);
      expect(find.text("Grade 2 · St. Bridget's Convent"), findsOneWidget);
      expect(find.text('Both trips'), findsOneWidget);
      expect(find.text('88 Main Street, Battaramulla'), findsOneWidget);
      expect(find.text('5.9 km · LKR 7,080 / month'), findsOneWidget);
      expect(find.text('Message from the parent'), findsOneWidget);
      expect(
        find.text(
          'Amaya is in Grade 2 and gets car sick, a front seat would help.',
        ),
        findsOneWidget,
      );

      // The parent can be called before deciding.
      await tester.tap(find.byType(CallButton));
      await settle(tester);
      expect(launcher.called, ['+94771234570']);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('approving asks first, then tells the parent and takes '
        'the seats', (tester) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');

      await revealAndTap(tester, find.widgetWithText(FilledButton, 'Approve seat'));
      expect(find.text('Approve a seat for Amaya Silva?'), findsOneWidget);
      // Nothing is sent before the driver confirms.
      expect(api.callsTo('POST', approvePath), isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'Approve seat'));
      await settle(tester);

      expect(api.callsTo('POST', approvePath), hasLength(1));
      expect(
        find.text('Seat approved. The parent has been notified.'),
        findsOneWidget,
      );
      expect(find.text('Waiting for your answer (0)'), findsOneWidget);
      expect(find.text('No requests waiting'), findsOneWidget);
      expect(find.text('You have answered every request.'), findsOneWidget);
      // The seat bars follow at once.
      expect(said('Morning: 5 of 14'), findsOneWidget);
      expect(said('Afternoon: 4 of 14'), findsOneWidget);

      await reveal(tester, find.text('Approved · parent notified'));
      expect(find.text('Already answered'), findsOneWidget);
      expect(find.text('Approve seat'), findsNothing);
    });

    testWidgets('"Cancel" in the question sends nothing', (tester) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');

      await revealAndTap(tester, find.widgetWithText(FilledButton, 'Approve seat'));
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settle(tester);

      expect(api.callsTo('POST', approvePath), isEmpty);
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
    });

    testWidgets('the bus is full: the server refuses and says on which '
        'trip', (tester) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');
      // What the server answered when the last seat was taken (captured).
      final refusal = fixtureMap('live_error_bus_full');
      api.fail(
        'POST',
        approvePath,
        refusal['status'] as int,
        refusal['message'] as String,
      );

      await revealAndTap(tester, find.widgetWithText(FilledButton, 'Approve seat'));
      await tester.tap(find.widgetWithText(TextButton, 'Approve seat'));
      await settle(tester);

      expect(find.text('The seat was not approved'), findsOneWidget);
      expect(
        find.text(
          "No seats are left on the morning trip of Live Test Driver's "
          'vehicle.',
        ),
        findsOneWidget,
      );
      await closeDialog(tester);

      // The request still waits, and the list was asked for again so the
      // seat bars show what is true now.
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
      expect(find.text('Amaya Silva'), findsOneWidget);
      expect(
        api.callsTo('GET', '/api/driver/requests').length,
        greaterThan(1),
      );
    });

    testWidgets('a full van is said before the driver tries', (tester) async {
      final api = server()
        ..reply(
          'GET',
          '/api/driver/requests',
          fixtureWith('driver_requests', {
            'seats': {'capacity': 14, 'morningUsed': 14, 'afternoonUsed': 3},
          }),
        );
      await startApp(tester, api);

      await openTab(tester, 'Requests');

      expect(said('Morning: 14 of 14 · full'), findsOneWidget);
      expect(find.text('14 of 14 · full'), findsOneWidget);
      await reveal(
        tester,
        find.text(
          'Your van has no free seat for these trips. Approval will be '
          'refused unless a seat is freed.',
        ),
      );
      // The button stays: the server has the last word.
      expect(find.text('Approve seat'), findsOneWidget);
    });

    testWidgets('declining with a reason for the parent', (tester) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');

      await revealAndTap(tester, find.widgetWithText(OutlinedButton, 'Decline'));
      expect(
        find.text('Decline the request for Amaya Silva?'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'The pickup point is off my route.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Decline request'));
      await settle(tester);

      expect(api.callsTo('POST', rejectPath).single.json, {
        'note': 'The pickup point is off my route.',
      });
      expect(
        find.text('Request declined. The parent has been notified.'),
        findsOneWidget,
      );
      expect(find.text('Waiting for your answer (0)'), findsOneWidget);
      await reveal(
        tester,
        find.text('Reason: The pickup point is off my route.'),
      );
      expect(find.text('Declined'), findsOneWidget);
    });

    testWidgets('"Keep the request" closes the question without '
        'declining', (tester) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');

      await revealAndTap(tester, find.widgetWithText(OutlinedButton, 'Decline'));
      await tester.tap(find.text('Keep the request'));
      await settle(tester);

      expect(api.callsTo('POST', rejectPath), isEmpty);
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
    });

    testWidgets('no connection while declining: the request stays', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);
      await openTab(tester, 'Requests');
      api.offline('POST', rejectPath);

      await revealAndTap(tester, find.widgetWithText(OutlinedButton, 'Decline'));
      await tester.tap(find.widgetWithText(FilledButton, 'Decline request'));
      await settle(tester);

      expect(find.text('The request was not declined'), findsOneWidget);
      await closeDialog(tester);
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
    });

    testWidgets('nothing waiting and nothing answered yet', (tester) async {
      final api = server()
        ..reply('GET', '/api/driver/requests', {
          'seats': {'capacity': 14, 'morningUsed': 4, 'afternoonUsed': 3},
          'requests': const <Object>[],
        });
      await startApp(tester, api);

      await openTab(tester, 'Requests');

      expect(find.text('Waiting for your answer (0)'), findsOneWidget);
      expect(find.text('No requests waiting'), findsOneWidget);
      expect(
        find.text(
          'When a parent asks for a seat in your van, the request '
          'appears here.',
        ),
        findsOneWidget,
      );
      expect(find.text('Already answered'), findsNothing);
    });

    testWidgets('the list cannot be loaded: Retry loads it', (tester) async {
      final api = server()
        ..fail('GET', '/api/driver/requests', 500, 'Internal Server Error');
      await startApp(tester, api);
      await openTab(tester, 'Requests');

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Amaya Silva'), findsNothing);

      api.fixture('GET', '/api/driver/requests', 'driver_requests');
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.text('Amaya Silva'), findsOneWidget);
    });
  });

  group('payments', () {
    testWidgets('each student\'s fee and whether it is paid', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);

      await openTab(tester, 'Payments');

      expect(find.text('Students (4)'), findsOneWidget);
      expect(said('Paid: 0'), findsOneWidget);
      expect(said('Due: 4'), findsOneWidget);
      expect(said('Overdue: 0'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsOneWidget);
      expect(find.text('LKR 5,760 · Nadeesha Perera'), findsOneWidget);
      // In words, not only in colour.
      expect(find.text('Due 2 Dec'), findsNWidgets(4));
      expect(api.unhandled, isEmpty);
    });

    testWidgets('"My payouts": this month line by line, the bank account '
        'and earlier payouts', (tester) async {
      await startApp(tester, demoDriverServer());
      await openTab(tester, 'Payments');

      await tester.tap(find.text('My payouts'));
      await settle(tester);

      expect(find.text('Payout for November 2026'), findsOneWidget);
      expect(find.text('Not paid out yet'), findsOneWidget);
      expect(find.text('Paid by parents (0)'), findsOneWidget);
      expect(find.text('NovaSys service fee 5%'), findsOneWidget);
      expect(find.text('Still unpaid (4) · paid out later'), findsOneWidget);
      expect(find.text('18,192.00'), findsOneWidget);
      // Only the end of the account number is shown.
      expect(find.text('Bank of Ceylon ••4417'), findsOneWidget);
      expect(find.text('0074154417'), findsNothing);
      expect(
        find.text('Your payouts are sent to this account'),
        findsOneWidget,
      );

      await reveal(tester, find.text('PO-202610-0001'));
      expect(find.text('Past payouts'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('13,520.40'), findsOneWidget);
      expect(
        find.text('Received 1 Nov · Bank of Ceylon ••4417'),
        findsOneWidget,
      );
      expect(find.text('Paid'), findsOneWidget);
    });

    testWidgets('the month switcher asks for the earlier month and stops '
        'at this one', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      await openTab(tester, 'Payments');
      // The phone's own clock decides which month is "this month".
      final today = ColomboTime.today(DateTime.now());
      final thisMonth = Month(today.year, today.month);
      expect(find.text(Fmt.month(thisMonth)), findsOneWidget);
      // Later months have no fees yet.
      final next = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
      );
      expect(next.onPressed, isNull);

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await settle(tester);

      expect(find.text(Fmt.month(thisMonth.previous)), findsOneWidget);
      expect(
        api.callsTo('GET', '/api/driver/earnings').last.query['month'],
        thisMonth.previous.toIso(),
      );

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await settle(tester);
      expect(find.text(Fmt.month(thisMonth)), findsOneWidget);
    });

    testWidgets('no bank account yet: said, with the way to add one', (
      tester,
    ) async {
      final api = demoDriverServer()
        ..reply(
          'GET',
          '/api/driver/profile',
          fixtureMap('driver_profile')
            ..remove('bankName')
            ..remove('bankAccountNo'),
        );
      await startApp(tester, api);
      await openTab(tester, 'Payments');
      await tester.tap(find.text('My payouts'));
      await settle(tester);

      expect(find.text('No bank account yet'), findsOneWidget);
      expect(find.text('Add it so NovaSys can pay you'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await settle(tester);
      expect(find.byType(BankScreen), findsOneWidget);
    });

    testWidgets('the payments cannot be loaded: Retry loads them', (
      tester,
    ) async {
      final api = demoDriverServer()
        ..fail('GET', '/api/driver/earnings', 500, 'Internal Server Error');
      await startApp(tester, api);
      await openTab(tester, 'Payments');

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsNothing);

      api.fixture('GET', '/api/driver/earnings', 'driver_earnings');
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.text('Students (4)'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsOneWidget);
    });
  });

  group('"I can\'t drive"', () {
    const ticketsPath = '/api/support/tickets';
    // The request the live test sent: for two days, Sat 28 and Sun 29
    // November. Its number changes with every capture.
    final ref = fixtureMap('live_leave_ticket')['ref'] as String;
    final earlier = '#$ref · Sat 28 Nov – Sun 29 Nov';

    Future<void> openLeave(WidgetTester tester) async {
      await revealAndTap(tester, find.text("I can't drive"));
      expect(find.byType(LeaveScreen), findsOneWidget);
    }

    testWidgets('the form: four reasons, today\'s date and the earlier '
        'requests', (tester) async {
      await startApp(tester, demoDriverServer());

      await openLeave(tester);

      expect(find.text("Can't drive"), findsOneWidget);
      for (final reason in [
        'Feeling sick',
        'Van breakdown',
        'Family emergency',
        'Planned leave',
      ]) {
        expect(find.text(reason), findsWidgets);
      }
      // Both dates start on today (by the phone's own clock).
      final today = ColomboTime.today(DateTime.now());
      expect(find.text(Fmt.shortWeekdayDate(today)), findsNWidgets(2));
      // A screen reader can choose a reason.
      expect(
        pressable(
          tester,
          find.bySemanticsLabel('Van breakdown, Needs a standby van'),
        ),
        isTrue,
      );

      await reveal(tester, find.text(earlier));
      expect(find.text('Earlier requests'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('sending it: the reason, the dates and the trips reach '
        'the admin, then the status is shown', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      await openLeave(tester);

      await tester.tap(find.text('Van breakdown'));
      await tester.pump();
      // Only the afternoon trip.
      await revealAndTap(tester, find.text('Both morning and afternoon'));
      expect(find.text('Which trip?'), findsOneWidget);
      await revealAndTap(tester, find.text('Afternoon'));
      await reveal(tester, find.byType(TextFormField));
      await tester.enterText(
        find.byType(TextFormField),
        'The gearbox failed near Nawala.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Send to admin'));
      await settle(tester);

      final today = ColomboTime.today(DateTime.now()).toIso();
      expect(api.callsTo('POST', ticketsPath).single.json, {
        'kind': 'SERVICE_REQUEST',
        'requestType': 'DRIVER_LEAVE',
        'subject': 'Van breakdown',
        'message':
            'Reason: Van breakdown\n'
            'Trips: Afternoon only\n'
            'Note: The gearbox failed near Nawala.',
        'dateFrom': today,
        'dateTo': today,
      });

      // The fake server answers with the request the live test sent, so
      // the status screen shows that one.
      expect(find.byType(LeaveStatusScreen), findsOneWidget);
      expect(find.byType(LeaveScreen), findsNothing);
      expect(find.text('Request sent'), findsOneWidget);
      expect(find.text('YOUR REQUEST · #$ref'), findsOneWidget);
      expect(find.text('Planned leave'), findsOneWidget);
      expect(find.text('Sat 28 Nov – Sun 29 Nov'), findsOneWidget);
      expect(find.text('Morning only'), findsOneWidget);
      expect(find.text('Sent to admin'), findsOneWidget);
      expect(find.text('Waiting for an admin'), findsOneWidget);
      await reveal(tester, find.text('No reply yet'));

      await tester.tap(find.widgetWithText(FilledButton, 'Back to today'));
      await settle(tester);
      expect(find.byType(LeaveStatusScreen), findsNothing);
      expect(find.byType(TodayTab), findsOneWidget);
    });

    testWidgets('no connection: the form stays filled in and says why', (
      tester,
    ) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      await openLeave(tester);
      api.offline('POST', ticketsPath);

      await tester.tap(find.text('Family emergency'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send to admin'));
      await settle(tester);

      expect(find.byType(LeaveScreen), findsOneWidget);
      expect(find.byType(LeaveStatusScreen), findsNothing);
      await reveal(
        tester,
        find.text(
          'We could not reach NovaSys. Check your mobile data or Wi-Fi '
          'and try again.',
        ),
      );

      // The connection is back: the same form is sent.
      api.fixture('POST', ticketsPath, 'live_leave_ticket');
      await tester.tap(find.widgetWithText(FilledButton, 'Send to admin'));
      await settle(tester);
      expect(
        api.callsTo('POST', ticketsPath).last.json['subject'],
        'Family emergency',
      );
      expect(find.byType(LeaveStatusScreen), findsOneWidget);
    });

    testWidgets('the server refuses the dates: its message is under the '
        'dates', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      await openLeave(tester);
      // HAND-WRITTEN refusal in the backend's error format: the live test
      // only sends valid dates.
      api.fail(
        'POST',
        ticketsPath,
        400,
        'Please correct the highlighted fields',
        fieldErrors: {'dateTo': 'The last day cannot be before the first'},
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Send to admin'));
      await settle(tester);

      expect(find.byType(LeaveScreen), findsOneWidget);
      expect(
        find.text('The last day cannot be before the first'),
        findsOneWidget,
      );
    });

    testWidgets('an answered request shows who replied and what', (
      tester,
    ) async {
      // HAND-WRITTEN: the live test cannot answer a ticket as an admin.
      // The four changed fields follow docs/API.md; the rest is captured.
      final api = demoDriverServer()
        ..reply('GET', ticketsPath, [
          fixtureWith('live_leave_ticket', {
            'status': 'RESOLVED',
            'response':
                'Saman Kumara (WP NB-2210) covers both days. Parents '
                'were told.',
            'respondedAt': '2026-11-25T03:10:00Z',
            'respondedByName': 'Admin Nimal',
          }),
        ]);
      await startApp(tester, api);
      await openLeave(tester);

      await revealAndTap(tester, find.text(earlier));

      expect(find.byType(LeaveStatusScreen), findsOneWidget);
      expect(find.text('Request answered'), findsOneWidget);
      // In words, not only in colour.
      expect(find.text('Resolved'), findsOneWidget);
      expect(find.text('An admin looked at it'), findsOneWidget);
      await reveal(tester, find.text('Reply from Admin Nimal'));
      expect(
        find.text(
          'Saman Kumara (WP NB-2210) covers both days. Parents were told.',
        ),
        findsOneWidget,
      );
      expect(find.text('No reply yet'), findsNothing);
    });
  });

  group('account', () {
    testWidgets('the tab sums up the vehicle, price, documents, bank and '
        'ratings', (tester) async {
      await startApp(tester, demoDriverServer());

      await openTab(tester, 'Account');

      expect(find.text('Ruwan Jayasinghe'), findsOneWidget);
      expect(find.text('+94712345001 · Verified driver'), findsOneWidget);
      expect(find.text('WP PH-4521'), findsOneWidget);
      expect(find.text('LKR 1,200/km'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('Bank of Ceylon ••4417'), findsOneWidget);
      await reveal(tester, find.text('4.7 ★ (3)'));
    });

    testWidgets('"My students": every child with the parent to call', (
      tester,
    ) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('My students'));

      expect(find.byType(StudentsScreen), findsOneWidget);
      expect(find.text('4 students'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsOneWidget);
      expect(find.text('Grade 5 - B · Visakha Vidyalaya'), findsOneWidget);
      expect(find.text('42 Lake Drive, Rajagiriya'), findsWidgets);
      expect(find.text('4.8 km · LKR 5,760 / month'), findsOneWidget);

      await tester.tap(find.byType(CallButton).first);
      await settle(tester);
      expect(launcher.called, ['+94771234567']);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('one student is "1 student", not "1 students"', (tester) async {
      final api = demoDriverServer()
        ..reply('GET', '/api/driver/students', [
          fixtureList('driver_students').first,
        ]);
      await startApp(tester, api);
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('My students'));

      expect(find.text('1 student'), findsOneWidget);
    });

    testWidgets('no students yet: said, with what makes one appear', (
      tester,
    ) async {
      final api = demoDriverServer()
        ..reply('GET', '/api/driver/students', const <Object>[])
        ..reply('GET', '/api/driver/routes', const <Object>[]);
      await startApp(tester, api);
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('My students'));

      expect(find.text('No students yet'), findsOneWidget);
      expect(
        find.text('A child appears here after you approve their seat request.'),
        findsOneWidget,
      );

      // The route has nothing to visit either.
      await tester.tap(find.text('My route'));
      await settle(tester);
      expect(find.byType(RouteScreen), findsOneWidget);
      expect(find.text('No route yet'), findsOneWidget);
    });

    group('"My route"', () {
      /// The list of stops in the panel over the map.
      Finder stopList() => find
          .descendant(
            of: find.byType(RouteOverview),
            matching: find.byType(Scrollable),
          )
          .first;

      Future<void> showStop(WidgetTester tester, String text) async {
        await tester.scrollUntilVisible(
          find.text(text),
          120,
          scrollable: stopList(),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> openRoute(WidgetTester tester, FakeApi api) async {
        await startApp(tester, api);
        await openTab(tester, 'Account');
        await revealAndTap(tester, find.text('My route'));
        expect(find.byType(RouteScreen), findsOneWidget);
      }

      testWidgets('the morning route: the homes first, then the schools, '
          'each with the drive to it, and the totals', (tester) async {
        await openRoute(tester, demoDriverServer());

        expect(
          find.bySemanticsLabel(
            'Map of the route with 5 stops in driving order.',
          ),
          findsOneWidget,
        );
        expect(find.text('Stops in order'), findsOneWidget);
        // A plan, not a trip under way: the parts are "First" and "Then".
        expect(
          find.bySemanticsLabel('Part 1 of 2: Pick up at homes. First'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Part 2 of 2: Drop at schools. Then'),
          findsOneWidget,
        );
        // Kavin and Sanuli wait at the same gate: one stop, not two.
        expect(find.text('5 stops'), findsOneWidget);
        expect(find.text('16.0 km'), findsOneWidget);
        expect(find.text('About 50 min'), findsOneWidget);
        expect(find.text('Order set by an admin'), findsNothing);
        expect(
          find.text('Road directions unavailable, showing straight lines'),
          findsNothing,
        );

        await showStop(tester, '1 · PICK UP AT HOMES');
        await showStop(tester, '3 Station Road, Kotte');
        expect(find.text('Home · Hiruni'), findsOneWidget);
        expect(find.text('3.4 km · 8 min drive'), findsOneWidget);
        await showStop(tester, 'Home · Kavin · Sanuli');
        expect(find.text('42 Lake Drive, Rajagiriya'), findsOneWidget);
        expect(find.text('2.9 km · 7 min drive'), findsOneWidget);
        await showStop(tester, 'Home · Thisal');
        expect(find.text('2.0 km · 5 min drive'), findsOneWidget);
        await showStop(tester, '2 · DROP AT SCHOOLS');
        await showStop(tester, 'School · Hiruni · Sanuli');
        expect(find.text('Visakha Vidyalaya'), findsOneWidget);
        expect(find.text('5.3 km · 13 min drive'), findsOneWidget);
        await showStop(tester, 'School · Kavin · Thisal');
        expect(find.text('Royal College'), findsOneWidget);
        expect(find.text('2.4 km · 6 min drive'), findsOneWidget);
        await showStop(
          tester,
          'This is the planned route. On the day, the stop of an absent '
          'student is left out.',
        );
        // Nothing on a plan is done or under way.
        expect(find.text('Done'), findsNothing);
        expect(find.text('Now'), findsNothing);
      });

      testWidgets('"Afternoon" switches to the other route: the schools '
          'first, then the homes', (tester) async {
        await openRoute(tester, demoDriverServer());

        await tester.tap(find.text('Afternoon'));
        await settle(tester);

        expect(
          find.bySemanticsLabel(
            'Map of the route with 4 stops in driving order.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Part 1 of 2: Collect at schools. First'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Part 2 of 2: Drop at homes. Then'),
          findsOneWidget,
        );
        // Hiruni only travels in the morning.
        expect(find.text('4 stops'), findsOneWidget);
        expect(find.text('14.8 km'), findsOneWidget);
        expect(find.text('About 45 min'), findsOneWidget);

        await showStop(tester, '1 · COLLECT AT SCHOOLS');
        await showStop(tester, 'School · Sanuli');
        expect(find.text('5.5 km · 13 min drive'), findsOneWidget);
        await showStop(tester, 'School · Thisal · Kavin');
        await showStop(tester, '2 · DROP AT HOMES');
        await showStop(tester, 'Home · Thisal');
        expect(find.text('15 Nawala Road, Nawala'), findsOneWidget);
        expect(find.text('4.9 km · 12 min drive'), findsOneWidget);
        await showStop(tester, 'Home · Kavin · Sanuli');
        expect(find.text('Hiruni'), findsNothing);
      });

      testWidgets('the panel can be raised over the map and lowered again '
          'with a button, for people who cannot drag', (tester) async {
        await openRoute(tester, demoDriverServer());
        final panelTop = tester.getTopLeft(stopList()).dy;

        await tester.tap(find.bySemanticsLabel('Show more of the list'));
        await settle(tester);
        expect(tester.getTopLeft(stopList()).dy, lessThan(panelTop - 100));

        await tester.tap(find.bySemanticsLabel('Show more of the map'));
        await settle(tester);
        expect(tester.getTopLeft(stopList()).dy, closeTo(panelTop, 1));
        expect(
          find.bySemanticsLabel('Show the whole route'),
          findsOneWidget,
        );
      });

      testWidgets('an order an admin arranged by hand, and roads that '
          'could not be looked up, are both said', (tester) async {
        // HAND-WRITTEN: the demo routes are in the server's own order and
        // follow the roads. The two flags follow docs/API.md.
        final routes = [
          for (final route in fixtureList('driver_routes'))
            {
              ...route as Map<String, dynamic>,
              'manualOrder': true,
              'roadBased': false,
            },
        ];
        await openRoute(
          tester,
          demoDriverServer()..reply('GET', '/api/driver/routes', routes),
        );

        expect(find.text('5 stops'), findsOneWidget);
        await showStop(tester, 'Order set by an admin');
        await showStop(
          tester,
          'Road directions unavailable, showing straight lines',
        );
      });

      testWidgets('the route cannot be loaded: Retry loads it', (
        tester,
      ) async {
        final api = demoDriverServer();
        await startApp(tester, api);
        await openTab(tester, 'Account');
        api.fail('GET', '/api/driver/routes', 500, 'Internal Server Error');

        await revealAndTap(tester, find.text('My route'));

        expect(find.text('Retry'), findsOneWidget);
        expect(find.byType(RouteOverview), findsNothing);
        // The switch stays where it is while there is nothing to show.
        expect(find.text('Morning'), findsOneWidget);
        expect(find.text('Afternoon'), findsOneWidget);

        api.fixture('GET', '/api/driver/routes', 'driver_routes');
        await tester.tap(find.text('Retry'));
        await settle(tester);

        expect(find.text('5 stops'), findsOneWidget);
      });
    });

    testWidgets('"My ratings": the average, the stars and the comments', (
      tester,
    ) async {
      await startApp(tester, demoDriverServer());
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('My ratings'));

      expect(find.byType(RatingsScreen), findsOneWidget);
      expect(said('Average 4.7 out of 5, 3 ratings'), findsOneWidget);
      expect(find.text('3 ratings'), findsOneWidget);
      expect(said('5 stars: 2'), findsOneWidget);
      expect(said('4 stars: 1'), findsOneWidget);
      expect(said('1 star: 0'), findsOneWidget);
      expect(
        find.text('“Always on time and very caring with the kids.”'),
        findsOneWidget,
      );
    });

    testWidgets('no ratings yet: said, with when they appear', (tester) async {
      final api = demoDriverServer()
        ..reply('GET', '/api/driver/ratings', const <Object>[]);
      await startApp(tester, api);
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('My ratings'));

      expect(find.text('No ratings yet'), findsWidgets);
      expect(
        find.text(
          'Parents can rate you once a month. Their ratings and comments '
          'appear here.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('signing out asks first, then returns to the welcome '
        'screen', (tester) async {
      await startApp(tester, demoDriverServer());
      await openTab(tester, 'Account');

      await revealAndTap(tester, find.text('Sign out'));
      expect(find.text('Sign out?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Sign out').last);
      await settle(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(DriverHome), findsNothing);
      expect(tokens.token, isNull);
      expect(realtime.connectedToken, isNull);
    });
  });

  group('finishing the account', () {
    const vehiclePath = '/api/driver/vehicle';

    Future<FakeApi> openSetup(WidgetTester tester) async {
      final api = demoDriverServer(
        profile: 'live_driver_profile_approved',
        documents: 'live_documents_uploaded',
      );
      await startApp(tester, api);
      await tester.tap(find.text('Complete account'));
      await settle(tester);
      expect(find.byType(SetupScreen), findsOneWidget);
      return api;
    }

    testWidgets('step 1 checks the vehicle on the phone before sending', (
      tester,
    ) async {
      final api = await openSetup(tester);

      expect(find.text('Step 1 of 4'), findsOneWidget);
      expect(find.text('Your vehicle'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await settle(tester);

      expect(find.text('Enter the number plate'), findsOneWidget);
      expect(find.text('Enter the number of student seats'), findsOneWidget);
      expect(api.callsTo('PUT', vehiclePath), isEmpty);
      expect(find.text('Step 1 of 4'), findsOneWidget);
    });

    testWidgets('the server\'s message for a field is shown under that '
        'field', (tester) async {
      final api = await openSetup(tester);
      // What the server answered to an empty vehicle (captured).
      final refusal = fixtureMap('live_error_vehicle_invalid');
      api.fail(
        'PUT',
        vehiclePath,
        refusal['status'] as int,
        refusal['message'] as String,
        fieldErrors: (refusal['fieldErrors'] as Map).cast<String, String>(),
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'WP LT-9127');
      await tester.enterText(find.byType(TextFormField).at(3), '12');
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await settle(tester);

      expect(api.callsTo('PUT', vehiclePath), hasLength(1));
      expect(find.text('Enter the number plate'), findsOneWidget);
      expect(find.text('Enter the number of student seats'), findsOneWidget);
      expect(find.text('Step 1 of 4'), findsOneWidget);
    });

    testWidgets('a saved vehicle leads to the price, with what parents '
        'will pay', (tester) async {
      final api = await openSetup(tester);

      await tester.enterText(find.byType(TextFormField).at(0), 'WP LT-9127');
      await tester.enterText(find.byType(TextFormField).at(1), 'Toyota HiAce');
      await tester.enterText(find.byType(TextFormField).at(3), '12');
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await settle(tester);

      final sent = api.callsTo('PUT', vehiclePath).single.json;
      expect(sent['registrationNo'], 'WP LT-9127');
      expect(sent['model'], 'Toyota HiAce');
      expect(sent['capacity'], 12);

      expect(find.text('Step 2 of 4'), findsOneWidget);
      expect(find.text('Your price'), findsOneWidget);
      // The account's price of LKR 1,200 per km, worked out for parents.
      expect(find.text('3 km from school'), findsOneWidget);
      expect(find.text('LKR 3,600 / month'), findsOneWidget);
      expect(find.text('LKR 10,800 / month'), findsOneWidget);

      // "Back" returns to the vehicle without leaving the steps.
      await tester.tap(find.widgetWithText(OutlinedButton, 'Back'));
      await settle(tester);
      expect(find.text('Step 1 of 4'), findsOneWidget);
    });

    testWidgets('"Finish later" leaves the steps and keeps a reminder', (
      tester,
    ) async {
      await openSetup(tester);

      await tester.tap(find.text('Finish later'));
      await settle(tester);

      expect(find.byType(SetupScreen), findsNothing);
      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.text('Complete your account'), findsOneWidget);
      // A screen reader hears the reminder as one button it can press.
      expect(
        pressable(
          tester,
          find.bySemanticsLabel('Complete your account, 1 of 4 steps done'),
        ),
        isTrue,
      );
    });
  });
}
