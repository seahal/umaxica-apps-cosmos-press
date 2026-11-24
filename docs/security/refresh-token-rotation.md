# OIDC Refresh at the Edit RP

As of the Press surface hard reset on 2026-11-10, this repository does not host an OIDC token
endpoint or issue and rotate provider refresh tokens. Edit ORG is the only retained browser RP. It
uses the configured external OIDC provider for authorization-code exchange and refresh; provider
token-family policy is owned by that provider and is not asserted here.

## Local refresh behavior

`RpRefreshCommitter` first takes a PostgreSQL session-level advisory lock for the local RP session.
It then checks the local session and provider binding under short row-lock transactions, records the
installed generation, and ends each transaction before HTTPS. A concurrent refresh for the same
session returns `superseded` before contacting the OP. The winning request dispatches once through
`OidcOpTokenClient`, verifies the returned access token, then reacquires the row locks before
installing. A concurrent revoke or changed generation prevents installation. The advisory lock is
released on every return and exception path; no row transaction spans the external request.

The RP does not resend a request whose outcome is indeterminate because the provider may have
rotated the presented credential. It clears the browser credentials and recovers through a new
authorization-code flow. A transport dependency failure keeps the existing credentials for retry; a
definitive provider refusal clears them. These decisions do not claim what the external provider
does with its refresh-token family.

## Related implementation

- `app/operations/rp_refresh_committer.rb`
- `app/adapters/oidc_op_token_client.rb`
- `app/controllers/concerns/browser_rp_authentication.rb`
- `app/controllers/concerns/oidc_callback.rb`
- `docs/identity/authority-boundary.md`
