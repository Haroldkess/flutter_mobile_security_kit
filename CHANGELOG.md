## 0.2.0-beta.3

- Link the hosted invoice simulation and credit the creator and publisher. No library changes.

## 0.2.0-beta.2

- Redesign the demo with responsive session controls, policy explanations and a timestamped activity log.
- Test invoice privacy and policy reset at four screen sizes. The security library is unchanged from beta.1.

## 0.2.0-beta.1

- Add Android window protection, iOS scene privacy and advisory device checks.
- Add session idle limits, named security profiles, policy expiry and per-action authorization.
- Add an opt-in mobile HTTPS transport with rotating leaf certificate pins and bounded JSON responses.
- Update secure storage to 11 and require Android API 24 or iOS 15. Test migrations on existing installations before upgrading.
- Include release controls in the interactive demo and regression tests for TLS and native storage.

## 0.1.0

- Add a fixed-duration session gate with lifecycle handling and biometric verification.
- Add a secure storage adapter and HTTPS origin policy for bearer tokens.
- Include a mobile example, a simulated browser demo and regression tests.
