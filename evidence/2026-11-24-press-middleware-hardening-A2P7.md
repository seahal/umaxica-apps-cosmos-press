# Press middleware hardening evidence

## Revision and scope

- `git rev-parse HEAD`: `7981bde7d07e8344574c96d55be10ec166492cc5` (Phase 1 commit).
- The Phase 2 working-tree changes affected every result below; the tree was uncommitted during
  verification. No `config/ci.rb` or `nanoid` files were changed.
- Scope: forwarded-header ordering, request-body bounds and path normalization, Press
  cookie-deletion finalization, health-probe reachability, and removal of unused Access/Visa
  middleware.

## Findings and changes

- The test middleware stack placed `TrustedForwardedHeaders` after Vite's index-0 proxy insertion. A
  named Rails initializer now moves it to index 0 after the Vite initializer and before middleware
  stack construction. The verified test stack starts with `TrustedForwardedHeaders`; it is followed
  by Vite, static/asset handling, and the remaining Rails middleware.
- `RequestBodySizeLimit` now runs before `Rack::MethodOverride`. It bounds JSON and structured
  `+json` requests and URL-encoded `POST`, `PUT`, `PATCH`, and `DELETE` requests to 1 MiB, with
  streaming overflow checks. Covered requests have repeated and trailing slashes normalized in
  `PATH_INFO`. Multipart uploads remain outside this boundary.
- The dead `VisaCspReportResponseBoundary` and `AuthPhaseRefusalResponseBoundary` classes,
  registrations, and Auth phase filter tests were removed. `CredentialDeletionFinalizer` remains a
  Press-owned exception boundary; Edit access, refresh, and local-session deletion paths now
  register their confirmed cookie deletions with it.

## Verification

- `direnv exec . env RAILS_ENV=test bin/rails middleware`: passed. Effective order begins with
  `TrustedForwardedHeaders`, and `RequestBodySizeLimit` precedes `Rack::MethodOverride`.
- `direnv exec . bin/rubocop`: 1,273 files inspected, 0 offenses.
- `direnv exec . bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error`: 0 errors,
  0 security warnings.
- `direnv exec . bin/rails test`: 3,728 runs, 42,286 assertions, 0 failures, 0 errors, 0 skips.
- `direnv exec . env RAILS_ENV=development bin/rails middleware` could not boot because the
  development `hotwire-spark` require raises
  `uninitialized constant ActionCable::Server::Broadcasting`.
  `direnv exec . env RAILS_ENV=production bin/rails middleware` stops at the application's explicit
  `production database is not configured` boot guard. The development and production effective
  stacks therefore remain unverified in this environment.
- The required `direnv exec . bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`
  wrapper stopped before scanning: its mandatory `--ensure-latest` check received no latest gem
  metadata and raised `NoMethodError` in `Brakeman.ensure_latest`. The direct bundled scan above
  completed successfully without that release-metadata check.

The full Rails run also emitted the installed `nanoid` gem's Ruby 4.0 frozen-string warning; the
dependency was left unchanged as requested.
