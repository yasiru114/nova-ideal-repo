import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/document_rules.dart';
import 'package:novasys_mobile/controllers/driver_documents_controller.dart';
import 'package:novasys_mobile/controllers/driver_profile_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/driver_profile.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/driver_profile_api.dart';
import 'package:novasys_mobile/services/file_picker_service.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';

void main() {
  DriverProfileController profileController(FakeApi api) =>
      DriverProfileController(
        api: DriverProfileApi(api.client),
        common: CommonApi(api.client),
      );

  group('DriverProfileController: which part of the app a driver may use', () {
    /// The controller after loading [profile] (a captured answer).
    Future<DriverProfileController> loadedWith(Object? profile) async {
      final api = FakeApi()..reply('GET', '/api/driver/profile', profile);
      final controller = profileController(api);
      await controller.load();
      return controller;
    }

    test('nothing is decided before the profile has loaded', () {
      final controller = profileController(FakeApi());
      expect(controller.stage, isNull);
      expect(controller.needsSetup, isFalse);
      expect(controller.setupStepsDone, 0);
    });

    test('PENDING_DOCUMENTS: the documents must be uploaded', () async {
      final controller = await loadedWith(
        fixture('driver_profile_no_documents'),
      );
      expect(controller.stage, DriverStage.documents);
      expect(controller.needsSetup, isFalse);
    });

    test('REJECTED: back to the documents, with the admin\'s note', () async {
      final controller = await loadedWith(
        fixtureWith('driver_profile_no_documents', {
          'verificationStatus': 'REJECTED',
          'reviewNote': 'The licence photo is too dark to read.',
        }),
      );
      expect(controller.stage, DriverStage.documents);
      expect(
        controller.profile?.reviewNote,
        'The licence photo is too dark to read.',
      );
    });

    test('UNDER_REVIEW: waiting for an administrator', () async {
      final controller = await loadedWith(
        fixture('driver_profile_under_review'),
      );
      expect(controller.stage, DriverStage.underReview);
    });

    test('APPROVED but the account is not complete: the setup', () async {
      final controller = await loadedWith(
        fixture('live_driver_profile_approved'),
      );
      expect(controller.stage, DriverStage.setup);
      expect(controller.needsSetup, isTrue);
      // Only the price per km is there (the server's default).
      expect(controller.setupStepsDone, 1);
    });

    test('"Finish later" opens the tabs; the reminder stays', () async {
      final controller = await loadedWith(
        fixture('live_driver_profile_approved'),
      );
      var notified = 0;
      controller.addListener(() => notified++);

      controller.postponeSetup();

      expect(controller.stage, DriverStage.active);
      expect(controller.needsSetup, isTrue);
      expect(notified, 1);
    });

    test('APPROVED and complete: the tabs', () async {
      final controller = await loadedWith(fixture('driver_profile'));
      expect(controller.stage, DriverStage.active);
      expect(controller.needsSetup, isFalse);
      expect(controller.setupStepsDone, 4);
    });

    test('suspended: the suspended screen', () async {
      final controller = await loadedWith(
        fixture('driver_profile_suspended'),
      );
      expect(controller.stage, DriverStage.suspended);
    });

    test('suspension overrides every verification state', () async {
      for (final status in VerificationStatus.values) {
        final controller = await loadedWith(
          fixtureWith('driver_profile', {
            'verificationStatus': status.wire,
            'suspended': true,
          }),
        );
        expect(controller.stage, DriverStage.suspended, reason: status.wire);
      }
    });

    test('a state this version does not know is treated as "not verified"', () async {
      final controller = await loadedWith(
        fixtureWith('driver_profile', {'verificationStatus': 'ON_HOLD'}),
      );
      expect(controller.stage, DriverStage.documents);
    });

    test('the four setup steps are counted one by one', () async {
      Future<int> stepsOf(Map<String, dynamic> changes) async {
        final controller = await loadedWith(
          fixtureWith('live_driver_profile_approved', changes),
        );
        return controller.setupStepsDone;
      }

      final complete = fixtureMap('live_driver_profile_complete');
      expect(await stepsOf({'pricePerKm': null}), 0);
      expect(await stepsOf({'pricePerKm': 0}), 0);
      expect(await stepsOf({'vehicle': complete['vehicle']}), 2);
      expect(await stepsOf({'schools': complete['schools']}), 2);
      expect(
        await stepsOf({'homeLatitude': 6.8689, 'homeLongitude': 79.8611}),
        2,
      );
      // An address without a point on the map is not enough.
      expect(await stepsOf({'homeAddress': '1 Test Lane'}), 1);
    });

    test('the account cannot be loaded: no stage, and the reason', () async {
      final api = FakeApi()..offline('GET', '/api/driver/profile');
      final controller = profileController(api);

      await controller.load();

      expect(controller.stage, isNull);
      expect(controller.loaded, isFalse);
      expect(controller.error?.kind, ApiErrorKind.noConnection);
    });

    test('refresh picks up an administrator\'s decision', () async {
      final api = FakeApi()
        ..fixture('GET', '/api/driver/profile', 'driver_profile_under_review');
      final controller = profileController(api);
      await controller.load();
      expect(controller.stage, DriverStage.underReview);

      api.reply(
        'GET',
        '/api/driver/profile',
        fixtureWith('driver_profile_under_review', {
          'verificationStatus': 'APPROVED',
        }),
      );
      await controller.refresh();

      expect(controller.stage, DriverStage.active);
    });

    test('a refresh that fails keeps the last known account', () async {
      final api = FakeApi()
        ..fixture('GET', '/api/driver/profile', 'driver_profile');
      final controller = profileController(api);
      await controller.load();

      api.offline('GET', '/api/driver/profile');
      await controller.refresh();

      expect(controller.stage, DriverStage.active);
      expect(controller.profile?.fullName, 'Ruwan Jayasinghe');
      expect(controller.error, isNull);
    });

    test('the profile returned after "Submit for review" is taken over', () {
      final controller = profileController(FakeApi());

      controller.apply(
        DriverProfile.fromJson(fixtureMap('live_driver_profile_submitted')),
      );

      expect(controller.loaded, isTrue);
      expect(controller.stage, DriverStage.underReview);
    });
  });

  group('DriverProfileController: finishing the account', () {
    late FakeApi api;
    late DriverProfileController controller;

    setUp(() async {
      api = FakeApi()
        ..fixture('GET', '/api/driver/profile', 'live_driver_profile_approved')
        ..fixture('GET', '/api/schools', 'schools');
      controller = profileController(api);
      await controller.load();
    });

    test('saving the vehicle sends the form, then reloads the profile '
        '(the server works out seats and "complete")', () async {
      api
        ..fixture('PUT', '/api/driver/vehicle', 'live_vehicle_saved')
        ..fixture('GET', '/api/driver/profile', 'live_driver_profile_complete');

      // The van the live test saved: its number plate is made up anew
      // on every run, so it is read from the capture.
      final saved = fixtureMap('live_vehicle_saved');
      final plate = saved['registrationNo'] as String;
      final seats = saved['capacity'] as int;

      final result = await controller.saveVehicle(
        VehicleInput(
          registrationNo: plate,
          capacity: seats,
          model: 'Toyota HiAce',
          modelYear: 2019,
          airConditioned: true,
          femaleAttendant: true,
        ),
      );

      expect(result.ok, isTrue);
      expect(result.value?.registrationNo, plate);
      expect(api.callsTo('PUT', '/api/driver/vehicle').single.json, {
        'registrationNo': plate,
        'model': 'Toyota HiAce',
        'modelYear': 2019,
        'capacity': seats,
        'airConditioned': true,
        'femaleAttendant': true,
      });
      expect(controller.profile?.vehicle?.capacity, seats);
      expect(controller.stage, DriverStage.active);
      expect(controller.busy, isFalse);
    });

    test('an invalid vehicle: the server names the fields', () async {
      final refusal = fixtureMap('live_error_vehicle_invalid');
      api.reply('PUT', '/api/driver/vehicle', refusal, status: 400);

      final result = await controller.saveVehicle(
        const VehicleInput(registrationNo: '', capacity: 0),
      );

      expect(result.ok, isFalse);
      expect(result.error?.fieldErrors, {
        'registrationNo': 'Enter the number plate',
        'capacity': 'Enter the number of student seats',
      });
      expect(controller.profile?.vehicle, isNull);
      expect(controller.stage, DriverStage.setup);
    });

    test('saving the price, the schools and the home point', () async {
      api.fixture('PUT', '/api/driver/profile', 'live_driver_profile_complete');

      final result = await controller.saveProfile(
        const DriverProfileInput(
          pricePerKm: 1200,
          pickupAreas: 'Test Town, Test Gardens',
          schoolIds: [2],
          homeAddress: '1 Test Lane, Colombo 05',
          homePoint: GeoPoint(6.8689, 79.8611),
        ),
      );

      expect(result.ok, isTrue);
      expect(api.callsTo('PUT', '/api/driver/profile').single.json, {
        'pricePerKm': 1200,
        'homeAddress': '1 Test Lane, Colombo 05',
        'homeLatitude': 6.8689,
        'homeLongitude': 79.8611,
        'pickupAreas': 'Test Town, Test Gardens',
        'schoolIds': [2],
      });
      expect(controller.profile?.schools.single.name, 'Royal College');
      expect(controller.profile?.homePoint, const GeoPoint(6.8689, 79.8611));
    });

    test('a double tap on Save sends one request', () async {
      api.fixture('PUT', '/api/driver/profile', 'live_driver_profile_complete');
      final gate = api.hold('PUT', '/api/driver/profile');

      final first = controller.saveProfile(
        const DriverProfileInput(pricePerKm: 1200),
      );
      final second = await controller.saveProfile(
        const DriverProfileInput(pricePerKm: 1200),
      );
      gate.complete();
      await first;

      expect(second.ignored, isTrue);
      expect(api.callsTo('PUT', '/api/driver/profile'), hasLength(1));
    });

    test('the schools to choose from are loaded once', () async {
      await controller.loadSchools();
      await controller.loadSchools();

      expect(controller.schools, isNotEmpty);
      expect(controller.schoolsError, isNull);
      expect(api.callsTo('GET', '/api/schools'), hasLength(1));
    });

    test('the schools cannot be loaded: the reason, then a retry works', () async {
      api.offline('GET', '/api/schools');
      await controller.loadSchools();
      expect(controller.schools, isEmpty);
      expect(controller.schoolsError?.isConnectivity, isTrue);
      expect(controller.schoolsLoading, isFalse);

      api.fixture('GET', '/api/schools', 'schools');
      await controller.loadSchools();
      expect(controller.schools, isNotEmpty);
      expect(controller.schoolsError, isNull);
    });
  });

  group('checkDocumentFile: the check on the device before an upload', () {
    test('PDF, JPG, JPEG and PNG are accepted, in any letter case', () {
      for (final extension in ['pdf', 'jpg', 'jpeg', 'png', 'PDF', 'Jpg']) {
        expect(
          checkDocumentFile(extension: extension, size: 2048),
          isNull,
          reason: extension,
        );
      }
    });

    test('any other type is refused', () {
      for (final extension in ['docx', 'heic', 'gif', 'exe', 'zip', '']) {
        expect(
          checkDocumentFile(extension: extension, size: 2048),
          UploadProblem.wrongType,
          reason: extension,
        );
      }
    });

    test('the limit is 5 MB: exactly 5 MB passes, one byte more does not', () {
      expect(AppConfig.maxUploadBytes, 5 * 1024 * 1024);
      expect(
        checkDocumentFile(extension: 'pdf', size: AppConfig.maxUploadBytes),
        isNull,
      );
      expect(
        checkDocumentFile(extension: 'pdf', size: AppConfig.maxUploadBytes + 1),
        UploadProblem.tooLarge,
      );
    });

    test('an empty file is refused', () {
      expect(
        checkDocumentFile(extension: 'png', size: 0),
        UploadProblem.empty,
      );
    });

    test('the type is checked first; an unknown size is checked later', () {
      expect(
        checkDocumentFile(extension: 'docx', size: 99999999),
        UploadProblem.wrongType,
      );
      expect(checkDocumentFile(extension: 'pdf'), isNull);
    });
  });

  group('DriverDocumentsController', () {
    late FakeApi api;
    late FakeFilePicker picker;
    late DriverProfileController profile;
    late DriverDocumentsController controller;

    setUp(() async {
      api = FakeApi()
        ..fixture('GET', '/api/driver/profile', 'driver_profile_no_documents')
        ..fixture('GET', '/api/driver/documents', 'driver_documents_incomplete')
        ..fixture('POST', '/api/driver/documents', 'live_documents_uploaded');
      picker = FakeFilePicker();
      profile = profileController(api);
      await profile.load();
      controller = DriverDocumentsController(
        api: DriverProfileApi(api.client),
        picker: picker,
        profile: profile,
      );
      await controller.load();
    });

    List<RecordedCall> uploads() => api.callsTo('POST', '/api/driver/documents');

    test('the list: two of the four required documents are added', () {
      expect(controller.slots, hasLength(5));
      expect(controller.requiredCount, 4);
      expect(controller.requiredAdded, 2);
      expect(controller.canSubmit, isFalse);
      expect(controller.rejected, isEmpty);
    });

    test('a chosen file is uploaded as a form with its type', () async {
      picker.choose('police-report.pdf', size: 4096);

      final outcome = await controller.upload(DocumentType.policeClearance);

      expect(outcome.ok, isTrue);
      expect(outcome.document?.docType, DocumentType.policeClearance);
      // The chooser was limited to the accepted types.
      expect(picker.opened.single, ['pdf', 'jpg', 'jpeg', 'png']);

      final sent = uploads().single;
      expect(sent.contentType, startsWith('multipart/form-data'));
      expect(sent.text, contains('name="type"'));
      expect(sent.text, contains('POLICE_CLEARANCE'));
      expect(sent.text, contains('filename="police-report.pdf"'));
      expect(sent.text, contains('application/pdf'));

      // The answer is the whole list again: now all four are there.
      expect(controller.requiredAdded, 4);
      expect(controller.canSubmit, isTrue);
      expect(controller.uploading, isNull);
    });

    test('the row shows progress while its file is on the way', () async {
      picker.choose('licence.jpg');
      final gate = api.hold('POST', '/api/driver/documents');

      final upload = controller.upload(DocumentType.drivingLicence);
      await Future<void>.delayed(Duration.zero);
      expect(controller.uploading, DocumentType.drivingLicence);
      expect(controller.canSubmit, isFalse);

      // A second upload cannot start meanwhile.
      final second = await controller.upload(DocumentType.nationalId);
      expect(second.cancelled, isTrue);

      gate.complete();
      await upload;
      expect(controller.uploading, isNull);
      expect(uploads(), hasLength(1));
    });

    test('closing the chooser without a file changes nothing', () async {
      picker.next = null;

      final outcome = await controller.upload(DocumentType.policeClearance);

      expect(outcome.cancelled, isTrue);
      expect(outcome.ok, isFalse);
      expect(uploads(), isEmpty);
      expect(controller.uploading, isNull);
    });

    test('a file of the wrong type is refused on the device: nothing is '
        'read and nothing is sent', () async {
      picker.choose('licence.docx');

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.problem, UploadProblem.wrongType);
      expect(outcome.fileName, 'licence.docx');
      expect(outcome.ok, isFalse);
      expect(picker.filesRead, 0);
      expect(uploads(), isEmpty);
      expect(controller.requiredAdded, 2);
    });

    test('a file over 5 MB is refused on the device', () async {
      picker.choose('scan.pdf', size: AppConfig.maxUploadBytes + 1);

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.problem, UploadProblem.tooLarge);
      expect(outcome.fileName, 'scan.pdf');
      expect(picker.filesRead, 0);
      expect(uploads(), isEmpty);
    });

    test('an empty file is refused on the device', () async {
      picker.choose('empty.png', size: 0);

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.problem, UploadProblem.empty);
      expect(uploads(), isEmpty);
    });

    test('a device that does not report the size: the file is measured '
        'after reading it', () async {
      picker.next = PickedFile(
        name: 'huge.jpg',
        size: null,
        read: () async => List<int>.filled(AppConfig.maxUploadBytes + 1, 0),
      );

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.problem, UploadProblem.tooLarge);
      expect(uploads(), isEmpty);
    });

    test('the server finds the file too large (413): its message', () async {
      final refusal = fixtureMap('live_error_upload_too_large');
      api.reply('POST', '/api/driver/documents', refusal, status: 413);
      picker.choose('scan.pdf');

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.ok, isFalse);
      expect(outcome.problem, isNull);
      expect(outcome.error?.kind, ApiErrorKind.tooLarge);
      expect(
        outcome.error?.message,
        'The file is too large. The limit is 5 MB.',
      );
      expect(controller.requiredAdded, 2);
      expect(controller.uploading, isNull);
    });

    test('the server finds the content is not what the name says (400)', () async {
      final refusal = fixtureMap('live_error_upload_wrong_type');
      api.reply('POST', '/api/driver/documents', refusal, status: 400);
      picker.choose('renamed.pdf');

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.error?.kind, ApiErrorKind.badRequest);
      expect(
        outcome.error?.message,
        'Only PDF, JPG and PNG files are accepted',
      );
    });

    test('no connection during the upload: a failure, not a crash', () async {
      api.offline('POST', '/api/driver/documents');
      picker.choose('scan.pdf');

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.error?.isConnectivity, isTrue);
      expect(controller.uploading, isNull);
    });

    test('a file that cannot be read from the device', () async {
      picker.next = PickedFile(
        name: 'gone.pdf',
        size: 100,
        read: () async => throw StateError('file was deleted'),
      );

      final outcome = await controller.upload(DocumentType.drivingLicence);

      expect(outcome.ok, isFalse);
      expect(
        outcome.error?.message,
        'The file could not be read. Choose it again.',
      );
      expect(uploads(), isEmpty);
    });

    test('a rejected document is listed until it is replaced', () async {
      // HAND-WRITTEN: no demo driver has a rejected document.
      final slots = fixtureList('driver_documents');
      final licence = (slots.first as Map).cast<String, dynamic>();
      api.reply('GET', '/api/driver/documents', [
        {
          ...licence,
          'document': {
            ...(licence['document'] as Map),
            'status': 'REJECTED',
            'reviewNote': 'The photo is too dark to read.',
          },
        },
        ...slots.skip(1),
      ]);

      await controller.load();

      expect(controller.rejected.single.docType, DocumentType.drivingLicence);
      expect(controller.rejected.single.needsNewFile, isTrue);
      // Every required slot has a file, so it can be sent again once the
      // driver has replaced the rejected one.
      expect(controller.canSubmit, isTrue);
    });

    test('"Submit for review" moves the driver to "Under review"', () async {
      api.fixture(
        'POST',
        '/api/driver/documents/submit',
        'live_driver_profile_submitted',
      );
      expect(profile.stage, DriverStage.documents);

      final result = await controller.submit();

      expect(result.ok, isTrue);
      expect(profile.stage, DriverStage.underReview);
    });

    test('submitting too early is refused with the list of what is missing', () async {
      final refusal = fixtureMap('live_error_submit_incomplete');
      api.reply('POST', '/api/driver/documents/submit', refusal, status: 400);

      final result = await controller.submit();

      expect(result.ok, isFalse);
      expect(
        result.error?.message,
        startsWith('Upload these documents first: Driving licence'),
      );
      expect(profile.stage, DriverStage.documents);
    });

    test('the list cannot be loaded', () async {
      api.fail('GET', '/api/driver/documents', 500, 'Internal Server Error');
      final fresh = DriverDocumentsController(
        api: DriverProfileApi(api.client),
        picker: picker,
        profile: profile,
      );

      await fresh.load();

      expect(fresh.loaded, isFalse);
      expect(fresh.error?.kind, ApiErrorKind.server);
      expect(fresh.canSubmit, isFalse);
    });
  });
}
