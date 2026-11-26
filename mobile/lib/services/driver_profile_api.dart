import '../models/driver.dart';
import '../models/driver_document.dart';
import '../models/driver_profile.dart';
import '../models/enums.dart';
import '../models/json.dart';
import 'api_client.dart';

/// The driver's own account: profile, vehicle, verification documents and
/// the ratings parents gave.
class DriverProfileApi {
  DriverProfileApi(this._client);

  static const String _base = '/api/driver';

  /// The content type the server expects for each accepted extension. It
  /// refuses an upload that names none, and one whose bytes do not match.
  static const Map<String, String> _contentTypes = {
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
  };

  final ApiClient _client;

  Future<DriverProfile> profile() async =>
      DriverProfile.fromJson(asMap(await _client.get('$_base/profile')));

  /// Saves the fields that are set in [input] and leaves the others.
  Future<DriverProfile> saveProfile(DriverProfileInput input) async =>
      DriverProfile.fromJson(
        asMap(await _client.put('$_base/profile', body: input.toJson())),
      );

  /// Creates the vehicle the first time and updates it afterwards.
  Future<Vehicle> saveVehicle(VehicleInput input) async => Vehicle.fromJson(
    asMap(await _client.put('$_base/vehicle', body: input.toJson())),
  );

  /// One slot per kind of document, with the file once it is uploaded.
  Future<List<DocumentSlot>> documents() async =>
      asList(await _client.get('$_base/documents'), DocumentSlot.fromJson);

  /// Uploads a file for [type], replacing an earlier one of that type.
  /// The server answers with every slot again, the new file included.
  Future<List<DocumentSlot>> uploadDocument({
    required DocumentType type,
    required String fileName,
    required List<int> bytes,
  }) async {
    final dot = fileName.lastIndexOf('.');
    final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    final json = await _client.upload(
      '$_base/documents',
      fileName: fileName,
      bytes: bytes,
      contentType: _contentTypes[extension],
      fields: {'type': type.wire},
    );
    return asList(json, DocumentSlot.fromJson);
  }

  /// Sends the documents to an administrator for review.
  Future<DriverProfile> submitDocuments() async => DriverProfile.fromJson(
    asMap(await _client.post('$_base/documents/submit')),
  );

  Future<List<Review>> ratings() async =>
      asList(await _client.get('$_base/ratings'), Review.fromJson);
}
