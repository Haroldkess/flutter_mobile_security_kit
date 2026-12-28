import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Platform adapter for one account's bearer token. Clear on logout.
class TokenVault {
  TokenVault({required this.key, FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage() {
    if (key.trim().isEmpty) throw ArgumentError('A storage key is required.');
  }

  final String key;
  final FlutterSecureStorage _storage;

  Future<void> save(String token) {
    _validateToken(token);
    return _storage.write(key: key, value: token);
  }

  Future<String?> read() => _storage.read(key: key);
  Future<void> clear() => _storage.delete(key: key);
}

void _validateToken(String value) {
  if (!RegExp(r'^[A-Za-z0-9._~+/-]+=*$').hasMatch(value)) {
    throw const FormatException('Invalid bearer token format.');
  }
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
  BearerPolicy(this.origin) {
    if (!_https(origin) ||
        origin.hasQuery ||
        (origin.path.isNotEmpty && origin.path != '/')) {
      throw ArgumentError('Supply a bare HTTPS origin.');
    }
  }
  final Uri origin;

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
    _validateToken(token);
    return {'Authorization': 'Bearer $token'};
  }
}
