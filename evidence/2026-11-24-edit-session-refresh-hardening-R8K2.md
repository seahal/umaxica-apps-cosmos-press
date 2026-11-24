# Edit Session and Refresh Hardening Evidence

## Revision and scope

- Date: 2026-11-24.
- Branch: `hotfix`.
- `git rev-parse HEAD`: `56a82cf1b4c0fe2ead7680d57548821f8462e795`.
- Uncommitted Phase 3 changes affected the results. The tests ran against the Phase 3 working tree
  based on that HEAD; this record is included in the Phase 3 commit.
- Scope: Phase 3 of [`press-security-hardening`](../specs/press-security-hardening/spec.md).

## Verification

- `direnv exec . bin/rubocop`: 1,273 files inspected, zero offenses.
- `direnv exec . bin/rails test`: 3,733 runs, 42,336 assertions, zero failures, zero errors, zero
  skips.
- Focused callback, forced sign-out, logout, cancel, and refresh concurrency tests: 54 runs, 385
  assertions, zero failures, zero errors, zero skips.
- The successful callback removed pre-sign-in `oidc_*` session values. Forced Browser RP credential
  cleanup also removed the seeded OIDC session value.
- Missing and expired Access cookies completed local logout only with the live local session and its
  bound Refresh credential. The unbound Refresh case returned 401 and left the local session active.
  Remote revocation was observed after local revocation.
- Concurrent refresh requests used independent PostgreSQL connections. The second request returned
  `superseded`; only one request submitted the single-use Refresh Token, and the first installed
  generation 1.
- The cancel link resolved to the existing Edit root GET route. Sign-out responses were no-store;
  the completion response included `Clear-Site-Data: "cache", "storage"`.
- `Gemfile` and `Gemfile.lock` contain no `inertia_rails` entry.
- No schema, `config/ci.rb`, or `nanoid` changes were made. The existing CSRF strategy was retained.

## Scope limits

The user-authorized Press Edit boundaries are covered. The referenced session-reset backlog's
broader cross-surface audit and the external provider lifetime and delivery guarantees remain open.
No production deployment or external provider behavior was verified.
