# Security model

The sample assumes a trusted operating system, an uncompromised Flutter process and a separate backend that authenticates users. Authentication results are local to a single controller. No biometric data is stored by this package.

## Session transitions

| Event | Result |
| --- | --- |
| Startup or process restart | Locked |
| Successful check while resumed | Unlocked for a fixed interval |
| Denied, cancelled or failed check | Locked |
| Another prompt while one is pending | Rejected |
| Inactive, including transient system overlays | Content removed. A valid unexpired session can return on resume. |
| Hidden, paused, detached, manual lock or expiry | Session invalidated. The next unlock requires a new check. |
| Late result from an invalidated attempt | Ignored, even after resume |

A pending verifier must settle before a second check can start. A verifier that never completes leaves the gate closed. Locking invalidates the result but does not dismiss the native sheet. Flutter lifecycle callbacks can be delayed or skipped. The gate cannot guarantee protection of OS snapshots, screen recordings or previously rendered frames. Evaluate native window protection and app-switcher redaction separately.

## Token handling

Use separate keys per account. On logout, lock first, stop outstanding requests and writes, clear storage, then revoke the server session. Handle storage errors explicitly. The vault does not automatically erase data on a UI lock. A header map already returned to a caller remains usable until discarded. Never log it. Never ship payment provider secrets in an app bundle.

## Boundaries

BearerPolicy checks the exact HTTPS origin. It allows any path there. Keep routes under application control. PinnedTransport adds leaf pinning on the same socket before requesting credentials. A timeout cannot retract bytes already sent. Never retry mutations without server-side idempotency. Pin rotation needs an overlap period and a recovery plan.

The iOS cover masks inactive windows. It cannot stop screenshots. Android requests FLAG_SECURE on the active window. Test every window and use one shield owner per engine. Remove protected content before explicitly disabling the shield. Device indicators can miss compromised phones or flag legitimate devices. Require server verification of attestation and identity for sensitive operations.

Only accept policy from your authenticated service. Persist the highest revision across restarts where rollback protection is needed. The SDK tracks it in memory only. Client clocks, build numbers and local checks can be manipulated. Apply independent server checks, including tenant permissions, rate limits and expiry. Use short-lived action-bound grants for writes. See the [example server](https://github.com/Haroldkess/flutter_mobile_security_kit/blob/main/server/README.md) for read-only semantics.

## Validation

Use the [device checklist](../example/README.md) on each supported OS. Test device backups, keychain access groups, credential revocation and recovery before production use.
