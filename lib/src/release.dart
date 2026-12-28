/// Result of checking the app build and a named operation.
enum ReleaseDecision {
  /// Policy permits the action.
  allowed,

  /// The policy is no longer valid.
  expired,

  /// All operations are suspended.
  maintenance,

  /// The installed build is too old.
  updateRequired,

  /// This operation is explicitly suspended.
  disabled,
}

/// Immutable emergency controls. Only accept policies from a trusted backend.
final class ReleasePolicy {
  /// A sequence number must increase whenever a new policy is issued.
  ReleasePolicy({
    required this.revision,
    required this.minimumBuild,
    required this.expiresAt,
    this.maintenance = false,
    Set<String> disabled = const {},
  }) : disabled = Set.unmodifiable(disabled) {
    if (revision < 1 ||
        minimumBuild < 1 ||
        !expiresAt.isUtc ||
        disabled.any((s) => !validFeature(s))) {
      throw const FormatException('Invalid release policy.');
    }
  }

  /// Parses a strict versioned wire format. Malformed values never become defaults.
  factory ReleasePolicy.fromJson(Map<String, Object?> json) {
    if (json case {
      'revision': final int revision,
      'minimumBuild': final int build,
      'expiresAt': final String expiry,
      'maintenance': final bool maintenance,
      'disabled': final List<Object?> flags,
    } when json.length == 5) {
      final date = DateTime.tryParse(expiry);
      if (date != null &&
          date.isUtc &&
          (expiry == date.toIso8601String() ||
              expiry == date.toIso8601String().replaceFirst('.000Z', 'Z')) &&
          flags.every((s) => s is String)) {
        return ReleasePolicy(
          revision: revision,
          minimumBuild: build,
          expiresAt: date,
          maintenance: maintenance,
          disabled: flags.cast<String>().toSet(),
        );
      }
    }
    throw const FormatException('Malformed release policy.');
  }

  /// Monotonic policy version within one release channel.
  final int revision;

  /// Lowest eligible integer build number.
  final int minimumBuild;

  /// Absolute UTC deadline.
  final DateTime expiresAt;

  /// Global maintenance switch.
  final bool maintenance;

  /// Named operations to block.
  final Set<String> disabled;

  /// Canonical operation identifiers prevent ambiguous whitespace and case.
  static bool validFeature(String name) =>
      RegExp(r'^[a-z][a-z0-9_.-]{0,63}$').hasMatch(name);

  /// Applies policy checks in precedence order.
  ReleaseDecision check({
    required int build,
    required String feature,
    DateTime? now,
  }) {
    if (!validFeature(feature)) throw ArgumentError('Invalid operation name.');
    if (!(now ?? DateTime.now()).isBefore(expiresAt)) {
      return ReleaseDecision.expired;
    }
    if (maintenance) return ReleaseDecision.maintenance;
    if (build < minimumBuild) return ReleaseDecision.updateRequired;
    if (disabled.contains(feature)) return ReleaseDecision.disabled;
    return ReleaseDecision.allowed;
  }
}
