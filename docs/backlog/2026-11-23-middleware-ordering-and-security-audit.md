# Middleware Ordering and Security Audit (Press)

Status: Closed (Press findings remediated under user authorization on 2026-11-24). Owner: Press.
Baseline: `971e5e7482d66b2a537e80d88459b33c9ba7e267` plus working tree. Standards: OWASP ASVS 5.0
(V3.4, V4.1, V5.2, V8.2). Implementation and verification findings are recorded in
`evidence/2026-11-24-press-middleware-hardening-A2P7.md`. The initial audit was read-only until the
findings were reviewed; the user authorized this remediation on 2026-11-24.

## Trigger

An audit of `umaxica-apps-cosmos-access` on 2026-11-23 found that `TrustedForwardedHeaders` was
inserted behind `ActionDispatch::HostAuthorization`, `ActionDispatch::SSL`, and index-`0` response
boundary middlewares, allowing untrusted peers' `X-Forwarded-*` headers to reach earlier middlewares
unstripped. Additional defects were found in `RequestBodySizeLimit` (unnormalized `PATH_INFO`,
uncovered endpoints) and response boundary / availability middlewares.

## Initial Observation in Press (`config/application.rb`)

- `config/application.rb:149-153`: `TrustedForwardedHeaders` is inserted before
  `ActionDispatch::RemoteIp`, which places it **after** `VisaCspReportResponseBoundary` (inserted at
  index `0`, line 160), `ActionDispatch::HostAuthorization`, `ActionDispatch::AssumeSSL`, and
  `ActionDispatch::SSL`.
- `config/application.rb:156`: `RequestBodySizeLimit` is inserted after `ActionDispatch::RequestId`.
- `config/application.rb:158-160`: `CredentialDeletionFinalizer`,
  `AuthPhaseRefusalResponseBoundary`, and `VisaCspReportResponseBoundary` are still registered in
  Press.

## Audit Scope

Inspect the full middleware stack (`bin/rails middleware` in development, test, and production
configurations) and every custom middleware under `lib/` and `config/initializers/`:

1. **Forwarded-header stripping order (`TrustedForwardedHeaders`)**:
   - Confirm whether untrusted direct peers can reach `VisaCspReportResponseBoundary`,
     `ActionDispatch::HostAuthorization`, `ActionDispatch::AssumeSSL`, or `ActionDispatch::SSL` with
     unstripped `Forwarded`, `X-Forwarded-Host`, `X-Forwarded-Proto`, `X-Forwarded-For`, or
     `CF-Connecting-IP`.
   - Evaluate moving `TrustedForwardedHeaders` to index `0` (outermost, ahead of all other
     middlewares).
2. **Pre-parser body size limits (`RequestBodySizeLimit`)**:
   - Verify whether `RequestBodySizeLimit` runs before `Rack::MethodOverride` and Rails parameter
     parsing, normalizes `PATH_INFO` (trailing/double slashes), and covers all relevant JSON and
     form POST endpoints.
3. **Cache-control and response boundary middlewares**:
   - Check whether Press personal/authenticated/error responses enforce appropriate `Cache-Control`
     headers and whether any boundary middleware relies on unstripped `X-Forwarded-Host`.
4. **Dead or leftover middlewares from the Cosmos split**:
   - Verify whether `VisaCspReportResponseBoundary`, `AuthPhaseRefusalResponseBoundary`, and
     `CredentialDeletionFinalizer` are still owned by Press or are leftover Access/identity
     middlewares that should be removed.
5. **Availability / routing / mounted-engine middlewares**:
   - Verify health probes (`/health/*`) remain reachable and plain Rack engines do not bypass
     intended guards.

## Expected Output

Record concrete findings (with exact file paths, line numbers, effective middleware order, and
impact) in `evidence/` or update this entry before proposing fixes.
