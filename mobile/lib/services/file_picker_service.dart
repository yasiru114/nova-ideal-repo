import 'package:file_picker/file_picker.dart';

/// A file the user chose on the device.
///
/// The name and size are known at once, so the app can refuse a file that
/// is too large or of the wrong type before reading it into memory.
class PickedFile {
  const PickedFile({required this.name, required this.size, required this.read});

  /// The file name with its extension, for example `licence.pdf`.
  final String name;

  /// Size in bytes, or null when the device does not report it.
  final int? size;

  /// Reads the whole file.
  final Future<List<int>> Function() read;

  /// The extension in lower case without the dot; empty when there is none.
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// Lets the user choose a file. Views and controllers never call the
/// plugin directly, so tests can supply a file without a device.
abstract class FilePickerService {
  /// Opens the system file chooser limited to [extensions] (lower case,
  /// without dots). Returns null when the user closes it without choosing.
  Future<PickedFile?> pick({required List<String> extensions});
}

/// The real chooser, from the `file_picker` plugin (web, Android, iOS).
class DeviceFilePickerService implements FilePickerService {
  @override
  Future<PickedFile?> pick({required List<String> extensions}) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    return PickedFile(
      name: file.name,
      size: await file.length(),
      read: file.readAsBytes,
    );
  }
}
