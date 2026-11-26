import 'enums.dart';
import 'json.dart';

/// The signed-in account (`UserDto`).
class User {
  const User({
    required this.id,
    required this.fullName,
    required this.role,
    this.email,
    this.phone,
    this.status,
    this.parentId,
    this.address,
    this.driverId,
    this.verificationStatus,
    this.suspended = false,
    this.suspensionReason,
  });

  factory User.fromJson(JsonMap json) => User(
    id: asInt(json['id']) ?? 0,
    fullName: asString(json['fullName']) ?? '',
    role: parseWire(UserRole.values, json['role']),
    email: asString(json['email']),
    phone: asString(json['phone']),
    status: parseWire(AccountStatus.values, json['status']),
    parentId: asInt(json['parentId']),
    address: asString(json['address']),
    driverId: asInt(json['driverId']),
    verificationStatus: parseWire(
      VerificationStatus.values,
      json['verificationStatus'],
    ),
    suspended: asBool(json['suspended']),
    suspensionReason: asString(json['suspensionReason']),
  );

  final int id;
  final String fullName;

  /// Null when the server sends a role this version does not know.
  final UserRole? role;
  final String? email;
  final String? phone;
  final AccountStatus? status;
  final int? parentId;
  final String? address;
  final int? driverId;

  /// Drivers only.
  final VerificationStatus? verificationStatus;
  final bool suspended;
  final String? suspensionReason;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'fullName': fullName,
    'role': role?.wire,
    'email': email,
    'phone': phone,
    'status': status?.wire,
    'parentId': parentId,
    'address': address,
    'driverId': driverId,
    'verificationStatus': verificationStatus?.wire,
    'suspended': suspended,
    'suspensionReason': suspensionReason,
  });
}

/// The reply to sign-in and registration (`AuthResponse`).
class AuthSession {
  const AuthSession({
    required this.token,
    required this.user,
    this.expiresInMinutes,
  });

  factory AuthSession.fromJson(JsonMap json) => AuthSession(
    token: asString(json['token']) ?? '',
    expiresInMinutes: asInt(json['expiresInMinutes']),
    user: User.fromJson(asMap(json['user'])),
  );

  final String token;
  final int? expiresInMinutes;
  final User user;
}

/// Body of `POST /api/auth/register`.
class RegisterInput {
  const RegisterInput({
    required this.role,
    required this.fullName,
    required this.phone,
    required this.password,
    this.email,
    this.licenseNo,
    this.nicNo,
    this.address,
  });

  final UserRole role;
  final String fullName;
  final String phone;
  final String password;
  final String? email;

  /// Drivers only.
  final String? licenseNo;
  final String? nicNo;
  final String? address;

  JsonMap toJson() => withoutNulls({
    'role': role.wire,
    'fullName': fullName.trim(),
    'phone': phone.trim(),
    'email': _blankToNull(email),
    'password': password,
    'licenseNo': _blankToNull(licenseNo),
    'nicNo': _blankToNull(nicNo),
    'address': _blankToNull(address),
  });
}

/// Body of `PUT /api/auth/me`.
class ProfileInput {
  const ProfileInput({required this.fullName, this.email, this.address});

  final String fullName;
  final String? email;
  final String? address;

  // An empty email or address is sent as "" on purpose: that is how the
  // parent clears a value they had saved before.
  JsonMap toJson() => withoutNulls({
    'fullName': fullName.trim(),
    'email': email?.trim(),
    'address': address?.trim(),
  });
}

String? _blankToNull(String? value) {
  final text = value?.trim() ?? '';
  return text.isEmpty ? null : text;
}
