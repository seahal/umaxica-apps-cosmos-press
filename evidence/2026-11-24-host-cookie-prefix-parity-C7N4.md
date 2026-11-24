# Press Edit Host Cookie Parity — Phase 4

- Scope: Phase 4 of [`press-security-hardening`](../specs/press-security-hardening/spec.md),
  acceptance AC-4.
- Revision under test: `1eadaddae8124312e82290db4370e863ab5134c1` (`git rev-parse HEAD` before the
  Phase 4 commit).
- Worktree qualification: uncommitted Phase 4 source, test and documentation changes were included
  in verification. Two unrelated edits to `podman/psql-pub/postgresql.conf` and
  `podman/psql-sub/postgresql.conf` were present and were not staged for this phase.
- Environment: repository `.envrc` via `direnv exec .`; no `direnv allow` was run.

## Verification

- These Phase 4 gate results were collected before the Phase 4 commit at the revision listed above.
- `direnv exec . bin/rubocop`: 1,274 files inspected, zero offenses.
- `direnv exec . bin/rails test`: 3,738 runs, 42,371 assertions, zero failures, zero errors, zero
  skips.
- Focused predicate, cookie options, naming contract, static invariant and Edit callback tests: 44
  runs, 263 assertions, zero failures, zero errors, zero skips.
- Forced-secure Edit lifecycle command:
  `direnv exec . env FORCE_SECURE_COOKIES=1 bin/rails test test/integration/edit_org_oidc_callback_test.rb:57`;
  1 run, 80 assertions, zero failures, zero errors, zero skips.

The integration test observed `__Host-session`, `__Host-rp-access`, `__Host-rp-refresh` and
`__Host-rp-session` across sign-in, refresh, sign-out and deletion responses. Each observed prefixed
header had `Secure` and `Path=/`, no `Domain`; RP credential deletion headers retained those
attributes.

## Final verification after the Phase 4 commit

- Revision: `564e5620c0f2b04d1ddeaaa7c3d3ebce8efb9a94` (`git rev-parse HEAD` when the final gates
  ran).
- `direnv exec . bin/rubocop`: 1,274 files inspected, zero offenses.
- `direnv exec . bun run check`: passed; Herb lint checked 17 files with zero offenses, and
  formatting, lint, typecheck and OpenAPI checks completed successfully.
- `direnv exec . bin/rails test`: 3,738 runs, 42,371 assertions, zero failures, zero errors, zero
  skips.
- The exact `direnv exec . bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` command
  passed with zero errors and zero security warnings when rerun with RubyGems release metadata
  access. Under the default network-restricted sandbox, its `--ensure-latest` step had raised
  `NoMethodError` because the latest gemspec was unavailable. The bundled command
  `direnv exec . bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error` also
  completed with zero errors and zero security warnings.

The final gates ran after all four phase commits at the revision above. The evidence and spec
disposition were updated afterward; those documentation-only updates do not change application or
test code.
