# Re-audit Rails session reset at authentication boundaries

Status: open (audit instruction recorded at the user's request on 2026-11-22). No implementation
change is authorized by this entry. Baseline: `971e5e7482d66b2a537e80d88459b33c9ba7e267` plus
working tree. The same audit is recorded in Access, Governance and Sphere; each repository owns its
own result.

## Task

Verify, path by path, that every authentication boundary on every surface of this repository:

1. resists session fixation (the authenticated state cannot be bound to an identifier an attacker
   obtained or planted before sign-in);
2. calls `reset_session` at sign-in, sign-out and forced sign-out (credential expiry, revocation,
   invalid credential), before writing any post-boundary session value;
3. leaves no signed-in page restorable from browser history after sign-out. Press does not bundle
   `inertia_rails`; confirm that, and confirm `Cache-Control` and `Clear-Site-Data` on sign-out
   pages instead.

Enumerate the boundaries from code, not from this entry. Report each as compliant, gap or not
applicable, with file and line. Record observations in `evidence/`; fix only after a scoped
decision.

## Checklist per boundary

- Authentication state lives in a credential issued fresh at the boundary (not in the Rails
  session), and no authentication decision reads a pre-sign-in session value.
- Session and credential cookies keep `__Host-` naming, host-only scope, `Secure` and `HttpOnly` in
  production (`lib/jit_session_cookie_config.rb`, `oidc_rp_cookie_name.rb`).
- `reset_session` runs at the boundary; values that must survive are read before it and rewritten
  after it. Pre-sign-in state (`:oidc_*` keys, OIDC pending flows) does not carry over.
- Sign-out also revokes the server-side session or token record. `reset_session` on the cookie store
  does not invalidate copies of an old cookie, so it is cleanup, not revocation.

## Starting observations (2026-11-22, read-only, not exhaustive)

- Sign-in: `app/controllers/concerns/oidc_callback.rb:158` (`complete_rp_cell_callback!`) issues
  fresh access and refresh cookies but does not call `reset_session`. Governance resets at the same
  boundary. `clear_oidc_session_state!` runs only on failure, so `:oidc_*` keys may persist.
- Fixation itself was not found exploitable: authentication does not read the Rails session, and the
  callback consumes a browser-bound pending flow for `state`.
- Sign-out: `oidc_rp_logout_launcher.rb:114` resets the session. Forced sign-out paths were not
  reviewed.

## 2026-11-24 scoped implementation disposition

The later user request authorized the Edit RP items in Phase 3 of
[`press-security-hardening`](../../specs/press-security-hardening/spec.md), not the full
cross-surface audit above. The Press callback now resets the Rails session after the local RP
session commits and before browser credentials are issued. Forced Browser RP credential cleanup
resets the Rails session after clearing the three RP cookies. The sign-out confirmation and redirect
are no-store; the completion response also clears browser cache and storage. `inertia_rails` is
absent from `Gemfile` and `Gemfile.lock`. The broader boundary inventory and non-Press surfaces
remain open. Phase-specific tests and evidence are recorded in the hardening spec and its evidence
record.
