# Read-only Firebase example

This optional Node 22+ service stays outside the pub archive. Run `npm ci --ignore-scripts` and `npm test`. Tests use a loopback server and injected synthetic verifiers. They cannot verify provider enrollment or live Firebase behavior.

For staging use a dedicated Firebase project, Application Default Credentials on the server and ALLOWED_APP_ID set to your registered app ID. Start with `npm start`. Put a trusted HTTPS gateway with rate limits in front of loopback port 8080. Pin its leaf certificate in Flutter. Do not log request headers.

GET /policy returns a public one-hour example policy. Replace it with a durable, monotonic policy store and refresh before expiry. The example stops serving invoices after an hour. X-Client-Build is a compatibility hint controlled by the client.

GET /invoice requires a verified X-Firebase-AppCheck token for the configured app and a Firebase bearer ID token with the invoiceReader custom claim. X-Step-Up-Grant must be a verified ID token for the same user showing an MFA sign-in less than two minutes ago. Refresh alone cannot advance auth_time. This proof is reusable within that interval and is appropriate only for this fictional read. For real data enforce tenant and record ownership. Bind writes to single-use action grants.

See [App Check verification](https://firebase.google.com/docs/app-check/custom-resource-backend) and [ID token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens).
