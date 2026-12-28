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

The policy expects an absolute HTTPS URI. It does not constrain paths, perform certificate pinning, inspect DNS, handle redirects, or enforce token expiry. Use the exact validated URI, reject redirects or revalidate every hop, and use normal TLS verification.

## What to validate before release

Exercise the device matrix in the [example guide](../example/README.md). Review device backup behavior, secure storage options and platform entitlements. Test sign-out during I/O, device enrollment changes, offline operation, account switching and API rejection. No device integrity, jailbreak detection, remote attestation or server-side authorization is included.
