/// Form checks that run before a request is sent. Pure Dart.
///
/// Each function returns the problem as a sentence for the user, or null
/// when the value is acceptable. The rules mirror the backend's so the
/// server rarely has to reject a form.
class Validators {
  const Validators._();

  static final RegExp _phone = RegExp(r'^\+?[0-9 \-]{9,16}$');
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _letter = RegExp(r'[A-Za-z]');
  static final RegExp _digit = RegExp(r'\d');

  static String? required(String? value, String message) =>
      (value ?? '').trim().isEmpty ? message : null;

  static String? phone(String? value, {bool optional = false}) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return optional ? null : 'Enter your mobile number';
    return _phone.hasMatch(text) ? null : 'Enter a valid mobile number';
  }

  static String? email(String? value, {bool optional = true}) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return optional ? null : 'Enter your email address';
    return _email.hasMatch(text) ? null : 'Enter a valid email address';
  }

  /// 8 to 72 characters with at least one letter and one number.
  static String? password(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Enter a password';
    if (text.length < 8 || text.length > 72) {
      return 'Password must be 8 to 72 characters';
    }
    if (!_letter.hasMatch(text) || !_digit.hasMatch(text)) {
      return 'Password must contain at least one letter and one number';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if ((value ?? '').isEmpty) return 'Enter the password again';
    return value == password ? null : 'The two passwords do not match';
  }

  /// The sign-in identifier: a mobile number or an email address.
  static String? identifier(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter your mobile number or email';
    if (text.contains('@')) return email(text, optional: false);
    return _phone.hasMatch(text) ? null : 'Enter a valid mobile number';
  }
}
