import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Platform adapter for one account's bearer token. Clear on logout.
class TokenVault {
  /// Use a distinct key per account.
  TokenVault({required this.key, FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage() {
    if (key.trim().isEmpty) throw ArgumentError('A storage key is required.');
  }

  /// Storage identifier, never the secret.
  final String key;
  final FlutterSecureStorage _storage;

  /// Store a valid bearer token.
  Future<void> save(String token) {
    validatedToken(token);
    return _storage.write(key: key, value: token);
  }

  /// Read the current value, or null if absent.
  Future<String?> read() => _storage.read(key: key);

  /// Delete the stored value.
  Future<void> clear() => _storage.delete(key: key);
}

String validatedToken(String? value) {
  if (value == null || value.length > 16384) {
    throw const FormatException("Invalid token.");
  }
  if (!RegExp(r'^[A-Za-z0-9._~+/-]+=*$').hasMatch(value)) {
    throw const FormatException('Invalid bearer token format.');
  }
  return value;
}

bool _https(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    !uri.authority.contains('@') &&
    !uri.hasFragment;

/// Builds headers only for the configured HTTPS origin. No network I/O.
/// Disable automatic redirects on the HTTP client and check each new target.
class BearerPolicy {
  /// Accept a single HTTPS origin without a path, query or fragment.
  BearerPolicy(this.origin) {
    if (!_https(origin) ||
        origin.hasQuery ||
        (origin.path.isNotEmpty && origin.path != '/')) {
      throw ArgumentError('Supply a bare HTTPS origin.');
    }
  }

  /// Exact origin trusted by the caller.
  final Uri origin;

  /// Checks scheme, host, port, credentials and fragment.
  bool allows(Uri target) =>
      _https(target) &&
      target.host == origin.host &&
      target.port == origin.port;

  /// Reject an untrusted destination before accessing secure storage.
  Future<Map<String, String>> headers(
    Uri target,
    Future<String?> Function() read,
  ) async {
    if (!allows(target)) {
      throw StateError('Destination outside configured origin.');
    }
    final token = await read();
    if (token == null) throw StateError('No stored token.');
    validatedToken(token);
    return {'Authorization': 'Bearer $token'};
  }
}
