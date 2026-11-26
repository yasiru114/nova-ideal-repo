import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The MVC split, checked by reading the `import` lines of every file in
/// `lib`. If someone calls the network from a screen or draws a widget
/// from a controller, one of these tests fails and names the file.
void main() {
  /// Every `import` and `export` of the Dart files in `lib/<folder>`,
  /// as "file: what it imports".
  List<String> importsIn(String folder) {
    final lines = <String>[];
    final files = Directory('lib/$folder')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/');
      for (final line in file.readAsLinesSync()) {
        final match = RegExp(r'''^(?:import|export)\s+['"]([^'"]+)['"]''')
            .firstMatch(line);
        if (match != null) lines.add('$path: ${match.group(1)}');
      }
    }
    return lines;
  }

  /// The imports in [folder] that match any of [forbidden].
  List<String> breaches(String folder, List<Pattern> forbidden) => [
    for (final line in importsIn(folder))
      if (forbidden.any((pattern) => line.split(': ').last.contains(pattern)))
        line,
  ];

  test('every layer has files (the folders were not renamed)', () {
    for (final folder in ['models', 'views', 'controllers', 'services']) {
      expect(importsIn(folder), isNotEmpty, reason: 'lib/$folder');
    }
  });

  test('MODELS are plain Dart: no Flutter, no screens, no network', () {
    expect(
      breaches('models', [
        'package:flutter/',
        'package:material_ui/',
        'package:provider/',
        'package:http/',
        '/views/',
        '/controllers/',
        '/services/',
      ]),
      isEmpty,
    );
  });

  test('VIEWS do no HTTP and no JSON, and never import a service', () {
    expect(
      breaches('views', [
        'package:http/',
        'dart:convert',
        'dart:io',
        '/services/',
        'package:stomp_dart_client/',
        'package:geolocator/',
        'package:flutter_secure_storage/',
        'package:shared_preferences/',
        'package:url_launcher/',
        'package:connectivity_plus/',
        'package:file_picker/',
        'package:http_parser/',
      ]),
      isEmpty,
    );
  });

  test('each device plugin is used by ONE service file, so a test can '
      'replace it with a fake', () {
    const owners = {
      'package:geolocator/': 'lib/services/location_service.dart',
      'package:file_picker/': 'lib/services/file_picker_service.dart',
      'package:url_launcher/': 'lib/services/launcher_service.dart',
      'package:connectivity_plus/': 'lib/services/connectivity_service.dart',
      'package:stomp_dart_client/': 'lib/services/realtime_service.dart',
      'package:shared_preferences/': 'lib/services/preferences_store.dart',
      'package:flutter_secure_storage/': 'lib/services/token_storage.dart',
      'package:http_parser/': 'lib/services/api_client.dart',
    };
    final all = importsIn('');
    for (final owner in owners.entries) {
      final users = {
        for (final line in all)
          if (line.contains(owner.key)) line.split(': ').first,
      };
      expect(users, {owner.value}, reason: owner.key);
    }
  });

  test('only the shared map widget imports the map package', () {
    final users = {
      for (final line in importsIn(''))
        if (line.contains('package:flutter_map/') ||
            line.contains('package:latlong2/'))
          line.split(': ').first,
    };
    expect(users, {'lib/views/common/app_map.dart'});
  });

  test('CONTROLLERS draw nothing: no widgets and no screens', () {
    expect(
      breaches('controllers', [
        'package:material_ui/',
        'package:flutter/widgets.dart',
        'package:flutter/material.dart',
        'package:flutter/cupertino.dart',
        'package:provider/',
        '/views/',
        'package:http/',
        'dart:convert',
      ]),
      isEmpty,
    );
    // A controller never needs a BuildContext either.
    final withContext = Directory('lib/controllers')
        .listSync()
        .whereType<File>()
        .where((file) => file.readAsStringSync().contains('BuildContext'))
        .map((file) => file.path);
    expect(withContext, isEmpty);
  });

  test('SERVICES know nothing about screens or controllers', () {
    expect(
      breaches('services', [
        'package:material_ui/',
        'package:flutter/',
        'package:provider/',
        '/views/',
        '/controllers/',
      ]),
      isEmpty,
    );
  });

  test('controllers are created in providers.dart and nowhere else in '
      'lib', () {
    final creators = <String>{};
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files.where((file) => file.path.endsWith('.dart'))) {
      final path = file.path.replaceAll(r'\', '/');
      if (path.startsWith('lib/controllers/')) continue;
      // "SomethingController(" that is not a type argument or a mention.
      final creates = RegExp(r'(?<![\w<.])[A-Z]\w*Controller\(')
          .allMatches(file.readAsStringSync());
      for (final match in creates) {
        final name = match.group(0)!;
        // Flutter's own controllers (text fields, tabs, scrolling) and the
        // map's controller belong to views.
        const flutterOwn = [
          'TextEditingController(',
          'ScrollController(',
          'TabController(',
          'DefaultTabController(',
          'PageController(',
          'AnimationController(',
          'MapController(',
          'AppMapController(',
          'DraggableScrollableController(',
        ];
        if (!flutterOwn.contains(name)) creators.add('$path: $name');
      }
    }
    expect(
      creators.where((line) => !line.startsWith('lib/providers.dart: ')),
      isEmpty,
    );
    expect(creators, isNotEmpty);
  });

  group('screens are opened by name', () {
    final routes = File('lib/core/routing/routes.dart').readAsStringSync();
    final router = File('lib/core/routing/app_router.dart').readAsStringSync();

    /// The constants of `Routes`: "driverTrip" -> "/driver/trip".
    final names = {
      for (final match in RegExp(
        r"static const String (\w+) = '([^']+)';",
      ).allMatches(routes))
        match.group(1)!: match.group(2)!,
    };

    test('the route names were found, and no two are the same address', () {
      expect(names.length, greaterThan(40));
      expect(names.values.toSet(), hasLength(names.length));
    });

    test('every route name is listed in Routes.all', () {
      final all = RegExp(
        r'static const Set<String> all = \{([^}]*)\}',
      ).firstMatch(routes)!.group(1)!;
      final listed = {
        for (final match in RegExp(r'\w+').allMatches(all)) match.group(0)!,
      };
      expect(listed, names.keys.toSet());
    });

    test('every route name has its screen in app_router.dart', () {
      final missing = [
        for (final name in names.keys)
          if (!router.contains('case Routes.$name:')) name,
      ];
      expect(missing, isEmpty);
    });

    test('a view opens a screen with a name from Routes, never with a '
        'hand-typed address', () {
      final typed = <String>[];
      final files = Directory('lib/views')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in files) {
        final found = RegExp(
          r'''(?:pushNamed|pushReplacementNamed|pushNamedAndRemoveUntil)\(\s*['"]''',
        ).hasMatch(file.readAsStringSync());
        if (found) typed.add(file.path);
      }
      expect(typed, isEmpty);
    });
  });

  group('the driver side follows the same split', () {
    List<String> filesNamed(String folder, RegExp pattern) => [
      for (final file in Directory('lib/$folder').listSync().whereType<File>())
        if (pattern.hasMatch(file.uri.pathSegments.last))
          file.uri.pathSegments.last,
    ];

    test('its services, controllers and views are where the parent\'s are', () {
      expect(filesNamed('services', RegExp(r'^driver_.*_api\.dart$')), [
        'driver_earnings_api.dart',
        'driver_profile_api.dart',
        'driver_requests_api.dart',
        'driver_sos_api.dart',
        'driver_trips_api.dart',
      ]);
      expect(
        filesNamed('controllers', RegExp(r'^(driver_|active_trip|sos_|trip_)')),
        containsAll([
          'active_trip_controller.dart',
          'driver_documents_controller.dart',
          'driver_earnings_controller.dart',
          'driver_leave_controller.dart',
          'driver_nav_controller.dart',
          'driver_profile_controller.dart',
          'driver_ratings_controller.dart',
          'driver_requests_controller.dart',
          'driver_students_controller.dart',
          'driver_today_controller.dart',
          'sos_controller.dart',
          'trip_location_controller.dart',
        ]),
      );
      expect(Directory('lib/views/driver').existsSync(), isTrue);
    });

    test('a driver view never imports a parent view, and the other way '
        'round: what both need lives in views/common', () {
      expect(breaches('views/driver', ['/parent/']), isEmpty);
      expect(breaches('views/parent', ['/driver/']), isEmpty);
      expect(breaches('views/common', ['/parent/', '/driver/']), isEmpty);
    });
  });
}
