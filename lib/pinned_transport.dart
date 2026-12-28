/// Mobile-only HTTPS transport. Import separately from the browser-safe API.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'flutter_mobile_security_kit.dart';

/// JSON client restricted to a single origin and a set of leaf certificate pins.
///
/// Each pin is the base64 SHA-256 digest of the complete DER certificate.
/// Maintain a backup pin before renewing. Redirects and proxies are disabled.
class PinnedTransport {
  /// Omit [context] to use platform trust roots. Never trust client-supplied roots.
  PinnedTransport({
    required this.api,
    required Set<String> pins,
    this.timeout = const Duration(seconds: 15),
    this.context,
    this.maxBytes = 1024 * 1024,
  }) : pins = Set.unmodifiable(pins) {
    if (pins.isEmpty ||
        pins.any(
          (p) =>
              p.length != 44 ||
              base64Decode(p).length != 32 ||
              base64Encode(base64Decode(p)) != p,
        )) {
      throw const FormatException('Expected base64 SHA-256 certificate pins.');
    }
    if (timeout <= Duration.zero || maxBytes < 1) {
      throw ArgumentError('Invalid transport limits.');
    }
  }

  /// Only this origin can be contacted.
  final BearerPolicy api;

  /// Immutable rotation set.
  final Set<String> pins;

  /// Total time budget including provider calls and response streaming.
  final Duration timeout;

  /// Optional additional test or enterprise trust configuration.
  final SecurityContext? context;

  /// Maximum decoded response bytes.
  final int maxBytes;

  Future<ConnectionTask<Socket>> _connect(
    Uri target,
    String? proxy,
    int? port,
  ) async {
    if (proxy != null || !api.allows(target)) {
      throw StateError('Destination rejected.');
    }
    final task = await SecureSocket.startConnect(
      target.host,
      target.port,
      context: context,
    );
    final verified = task.socket.then((socket) {
      final cert = socket.peerCertificate;
      if (cert == null ||
          !pins.contains(base64Encode(sha256.convert(cert.der).bytes))) {
        socket.destroy();
        throw const HandshakeException('Certificate pin mismatch.');
      }
      return socket;
    });
    return ConnectionTask.fromSocket<Socket>(verified, task.cancel);
  }

  /// Read release controls without requiring an already unlocked session.
  Future<ReleasePolicy> fetchPolicy(Uri target) async =>
      ReleasePolicy.fromJson(await _request(target, null, null, null));

  /// Send a GET, or a JSON POST if [body] is supplied. No automatic retries.
  /// The server must verify user, app and action credentials independently.
  Future<Map<String, Object?>> send(
    Uri target, {
    required SecurityKit kit,
    required String feature,
    Map<String, Object?>? body,
  }) => _request(target, kit, feature, body);

  Future<Map<String, Object?>> _request(
    Uri target,
    SecurityKit? kit,
    String? feature,
    Map<String, Object?>? body,
  ) async {
    if (!api.allows(target) || kit != null && !kit.api.allows(target)) {
      throw StateError('Origin rejected.');
    }
    final client = HttpClient(context: context)
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = _connect
      ..connectionTimeout = timeout;
    var closed = false;
    final epoch = kit?.session.generation;
    void check() {
      if (closed ||
          kit != null &&
              (!kit.session.unlocked ||
                  kit.session.generation != epoch ||
                  kit.decision('session') != ReleaseDecision.allowed ||
                  kit.decision(feature!) != ReleaseDecision.allowed)) {
        throw StateError('No current authorization.');
      }
    }

    Future<Map<String, Object?>> run() async {
      final payload = body == null ? null : utf8.encode(jsonEncode(body));
      check();
      final request = await client.openUrl(
        payload == null ? 'GET' : 'POST',
        target,
      );
      request.followRedirects = false;
      check();
      if (kit != null) {
        final headers = await kit.authorize(target, feature: feature!);
        check();
        headers.forEach(request.headers.set);
      }
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (payload != null) {
        request.headers.contentType = ContentType.json;
        request.contentLength = payload.length;
        request.add(payload);
      }
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      if (response.headers.contentType?.mimeType != 'application/json') {
        throw const FormatException('Expected JSON.');
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        check();
        if (bytes.length + chunk.length > maxBytes) {
          throw const FormatException('Response exceeds limit.');
        }
        bytes.addAll(chunk);
      }
      check();
      final result = jsonDecode(utf8.decode(bytes));
      if (result is! Map<String, Object?>) {
        throw const FormatException('Expected an object.');
      }
      return result;
    }

    try {
      return await run().timeout(timeout);
    } finally {
      closed = true;
      client.close(force: true);
    }
  }
}
