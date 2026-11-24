# Press Middleware and Browser Credential Hardening

Status: implementing. Acceptance authority: user request on 2026-11-24; execute the four phases in
order on `hotfix`, with one commit per phase.

## Purpose and boundaries

Close the reported ERB lint and request-boundary gaps, then harden Edit browser credential cleanup,
logout and refresh behavior, and secure-cookie production parity. The users are the staff member
using Edit and clients sending requests to Press's public surfaces. The relevant assets are trusted
host and client-IP context, request-parser resources, and Edit's local session and browser
credentials.

An untrusted direct peer may forge forwarding headers or send an oversized request body. A browser
may present a refused credential, race a single-use refresh credential, or receive a prefixed cookie
deletion without its required transport attributes. Each Press surface and Edit's RP credential
state remain isolated; this change does not add Auth or Visa ownership to Press.

Scope is limited to the four user-listed phases and their affected tests and current documentation.
There are no schema changes. Preserve `:header_or_legacy_token`; do not modify `config/ci.rb` or
`nanoid`.

## Acceptance

- AC-1: Herb reports zero offenses, including info and hint, across the repository views; the three
  requested template edits preserve rendered behavior and their relevant tests pass.
- AC-2: `TrustedForwardedHeaders` is outermost. `RequestBodySizeLimit` runs before method override
  and parameter parsing, bounds JSON and URL-encoded form bodies, canonicalizes paths in its error
  response, and does not block `/health/*`. Tests cover middleware order, all forwarded-header
  stripping, request-size boundaries and health reachability. Dead Access/Visa response filters are
  removed; any Press-owned credential deletion finalizer is wired to the Press RP deletion path.
- AC-3: Edit clears stale OIDC workflow session state at sign-in, completes local revocation when
  logout starts with an absent or expired access cookie and a valid locally bound refresh
  credential, serializes concurrent refreshes per session and generation, and posts the sign-out
  cancel action to a defined route. Public-boundary tests cover each outcome.
- AC-4: One secure-cookie predicate controls both `__Host-` naming and the `Secure` attribute in
  every environment. Forced-secure integration coverage checks Edit sign-in, refresh, sign-out and
  deletion attributes; a static guard rejects bare credential literals and invalid scope options.
- AC-5: The final verification commands requested by the user pass with zero offenses, failures,
  errors or skips.

## Ordered execution and verification

1. Phase 1: ERB lint and focused view/integration tests; commit the view-only cleanup.
2. Phase 2: inspect middleware and route behavior, fix ordering and request limits, remove or align
   split leftovers, and verify middleware, header and health behavior.
3. Phase 3: fix the Edit sign-in, logout, refresh and cancel-route boundaries and run focused plus
   full Rails checks.
4. Phase 4: unify prefixed-cookie naming and security attributes, add integration and static
   coverage, and run the full final gate.

The Edit RP refresh implementation uses a PostgreSQL session-level advisory lock before reading the
installed generation. The lock spans dispatch and installation but no row transaction spans the
network call. A concurrent request for the same local session returns `superseded` before dispatch;
installation still checks that the session, binding and generation remain valid.

### Phase 3 verification disposition

- AC-3 callback and forced-sign-out resets: `test/integration/edit_org_oidc_callback_test.rb` and
  `test/controllers/concerns/browser_rp_authentication_test.rb`.
- AC-3 missing/expired access and mismatched-refresh outcomes:
  `test/integration/oidc_rp_logout_registered_rp_matrix_test.rb`.
- AC-3 concurrent refresh dispatch: `test/operations/rp_refresh_logout_concurrency_test.rb`.
- AC-3 cancel route and browser history headers:
  `test/controllers/edit/org/sign/outs_controller_test.rb` and the logout integration matrix.
- Phase gate: RuboCop reports zero offenses; the full Rails suite reports zero failures, errors and
  skips. Results and revision qualification are in
  [`Phase 3 evidence`](../../evidence/2026-11-24-edit-session-refresh-hardening-R8K2.md).

### Phase 4 verification disposition

- AC-4 shared predicate and environment behavior: `test/unit/jit/session_cookie_config_test.rb`,
  `test/unit/core/cookie_options_test.rb`, and
  `test/unit/oidc_rp_browser_credential_contract_test.rb`.
- AC-4 forced-secure Edit sign-in, refresh, sign-out and deletion attributes:
  `test/integration/edit_org_oidc_callback_test.rb`, executed with `FORCE_SECURE_COOKIES=1` set
  before Rails boots.
- AC-4 literal-name and prefixed scope guards:
  `test/security/invariants/host_cookie_contract_invariant_test.rb`.
- Phase gate and full final verification results are recorded in
  [`Phase 4 evidence`](../../evidence/2026-11-24-host-cookie-prefix-parity-C7N4.md).
- AC-5 RuboCop, `bun run check`, the exact Brakeman command and the full Rails suite passed after
  all four phase commits; results are recorded in Phase 4 evidence.
- AC-2 runtime middleware inspection passed in test. Development middleware boot stopped in the
  development-only `hotwire-spark` dependency with an uninitialized
  `ActionCable::Server::Broadcasting` constant. Production middleware boot stopped at the explicit
  production-database guard. The development and production effective stacks remain unverified, so
  this spec stays implementing pending those environments.

Each phase is committed before the next begins. The verification commands are the explicit
`direnv exec .` commands in the user request; no `direnv allow` is run.

## Material verification limits

`config/application.rb` intentionally prevents production boot until a production database is
configured. Development middleware inspection may also depend on development-only gems. Record these
runtime limits and any successful static or test-environment evidence without inventing a production
configuration or claiming an unavailable stack was verified.
