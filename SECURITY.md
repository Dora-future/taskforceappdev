# Task Force security implementation

## What this prototype implements

- `security-page.html` is a local developer demonstration. It generates a six-digit one-time code with the browser cryptographic random number generator, expires it after two minutes, limits verification to five tries, and keeps the code in page memory. The code is not a login credential and is never sent to a server.
- The security page can export known Task Force prototype `localStorage` keys to JSON, show those keys, and remove those keys after a confirmation step.
- Product analytics are shown as off by default. No analytics are transmitted by the prototype.
- Settings and navigation link the security screen into the existing HTML demo.

## Limits

This is not production authentication, MFA, GDPR compliance, or a security certification. Static HTML and JavaScript can be read and changed by the user; local storage is accessible to scripts running on the same origin and is not encrypted by this implementation. The delete/export controls cover only the listed prototype keys in the current browser. They cannot locate backups, server records, browser sync copies, or data held by another service. Do not put real passwords, recovery codes, health information, or other sensitive data into this demo.

## Before connecting real users

1. **Define processing first.** Inventory personal data, purposes, recipients/processors, retention periods, international transfers, and the legal basis for each purpose. Publish an understandable privacy notice before collection. Use separate, optional consent for any processing that actually relies on consent; a toggle alone does not establish a lawful basis.
2. **Minimise and protect data.** Avoid collecting diagnoses or other special-category health data unless a documented purpose and suitable Article 9 condition and safeguards have been established. Keep task content out of analytics and ordinary logs. Set retention and deletion rules, encrypted backups, and verified restore/deletion procedures.
3. **Use a real identity boundary.** Put authentication and authorization on a server or a reputable identity provider. Never accept a code because client-side JavaScript says it is valid. Enforce MFA, expiry, attempt limits, replay prevention, recovery, and session revocation server-side. Prefer phishing-resistant passkeys/WebAuthn where practical; if using TOTP, protect the enrolled secret and require a separate recovery process.
4. **Protect sessions and transport.** Use HTTPS everywhere, secure `HttpOnly` and `SameSite` session cookies, CSRF protections for cookie-authenticated mutations, short-lived sessions with revocation, strict origin/CORS rules, a restrictive Content Security Policy, and dependency updates. Do not store access tokens, passwords, or MFA secrets in `localStorage`.
5. **Apply access controls and monitoring.** Enforce least privilege on every server resource, validate inputs, use parameterized database operations, rate-limit login and recovery endpoints, record security events without logging secrets or task content, and prepare an incident response process.
6. **Build data-subject request handling.** Authenticate the requester, support access/correction/portability/objection/restriction/erasure requests where applicable, track deadlines and exceptions, and propagate deletion to processors and backups according to documented retention rules. Export only the requester’s data and exclude credentials/secrets.
7. **Assess risk and responsibility.** Identify the controller, processors, and contact route; maintain records and processor agreements where required; assess whether a DPIA is required before high-risk processing; and prepare a personal-data breach process. Ask a qualified privacy/security reviewer to assess the actual deployment and jurisdiction before describing it as compliant.

The relevant GDPR framework includes the principles and storage limitation in Article 5, transparency and data-subject rights in Articles 12–22, data protection by design in Article 25, security of processing in Article 32, and breach notification duties in Articles 33–34. The applicable legal basis, rights, exceptions, and obligations depend on the real processing context; this prototype does not decide them.

## Verification steps for the developer

- Open `security-page.html` locally. Generate a code, copy it, verify it, and confirm an incorrect code consumes an attempt. Confirm the timer expires and the sixth failure is blocked.
- Add a harmless demo key such as `tfSettings` in the browser storage, export it, inspect the JSON, then use **Delete local prototype data** and confirm only the listed Task Force demo keys are removed.
- Inspect the browser network panel: this static page should make no application network requests.
- Before release, add server-side security tests for MFA expiry/replay/rate limits, authorization isolation, CSRF, session revocation, export scoping, deletion propagation, backup retention, and audit-log redaction.

## Primary reference

- [Regulation (EU) 2016/679 (GDPR), EUR-Lex](https://eur-lex.europa.eu/eli/reg/2016/679/oj/eng/)
