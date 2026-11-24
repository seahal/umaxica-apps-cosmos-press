# CSRF and XSS security audit findings

Status: open (read-only static audit recorded on 2026-11-22). No implementation change is authorized
by this entry. Baseline: `971e5e7482d66b2a537e80d88459b33c9ba7e267` plus working tree. Companion
entries exist in Access, Governance and Sphere; each repository owns its own findings and follow-up
decisions.

## Summary

| Severity               | CSRF | XSS | Total |
| :--------------------- | :--: | :-: | :---: |
| High                   |  0   |  0  |   0   |
| Medium                 |  0   |  0  |   0   |
| Low (defense-in-depth) |  2   |  2  |   4   |
| Informational          |  3   |  1  |   4   |

No exploitable High or Medium CSRF or XSS vulnerabilities were identified. Press has zero custom
frontend JavaScript/TypeScript/React/Inertia/Stimulus (`src/` contains only CSS), and all active
screens are pure server-rendered ERB with Rails forms.

## Findings

### [Low / Defense-in-Depth] CSRF-1: `BrowserRpUnsafeRequestRefresh` allows `Sec-Fetch-Site: same-site` (Remediated 2026-11-22)

- **Resolution (2026-11-22)**: Restricted `browser_rp_fetch_metadata_allowed?` in
  `app/controllers/concerns/browser_rp_unsafe_request_refresh.rb` to `same-origin` only.

- **Locations**:
  - `app/controllers/concerns/browser_rp_unsafe_request_refresh.rb:12-58`
  - `app/controllers/edit/org/application_controller.rb:31, 61`
- **Observed behavior**: `authenticate_browser_rp_unsafe_request!` runs as a `prepend_before_action`
  before Rails' `verify_authenticity_token`. `browser_rp_fetch_metadata_allowed?` permits
  `%w(same-origin same-site)`, which is looser than Rails 8.2's `:header_or_legacy_token` policy
  (`same-origin` / `none`).
- **Why not exploitable today**: `browser_rp_origin_allowed?` (exact `request.base_url` match, empty
  `browser_rp_trusted_origins`) and `verified_request_for_forgery_protection?` block
  sibling-subdomain requests.
- **Proposed remediation**:
  - Restrict `browser_rp_fetch_metadata_allowed?` to `same-origin` only.
  - Note: line 32 calls `verified_request_for_forgery_protection?`, which is not defined in `app/`
    or `lib/` and depends on the pinned Rails `main` commit (`9ba8b1ed`). Confirm compatibility when
    upgrading Rails.

### [Low / Defense-in-Depth] CSRF-2: RP credential cookies override production `SameSite=Strict` default to `SameSite=Lax`

- **Locations**:
  - `app/services/oidc_rp_browser_credential_contract.rb:107-115`
  - `config/environments/production.rb:237`
- **Observed behavior**: `__Host-rp-access`, `__Host-rp-refresh` and `__Host-rp-session` are issued
  with `same_site: :lax` (matching `__Host-session`, which needs `Lax` for OIDC callback redirects).
- **Impact**: No state-changing CSRF is possible because all mutations require unsafe HTTP methods
  with CSRF protection. However, cross-site top-level `GET` navigations include RP cookies and can
  trigger `BrowserRpSafeRequestRefresh#authenticate_browser_rp_safe_request!` to rotate the OP
  refresh token when the access cookie is expired.
- **Proposed remediation**: Evaluate moving `__Host-rp-refresh` (or all RP credential cookies) to
  `same_site: :strict` where top-level navigation UX allows.

### [Low / Defense-in-Depth] XSS-1: Unrouted template uses `simple_format(@content_entry.body)`

- **Location**: `app/views/shared/content_entries/show.html.erb:9` (and `index.html.erb:1-27`)
- **Observed behavior**: `<div class="ui-prose"><%= simple_format(@content_entry.body) %></div>`.
  Currently unreferenced and unrouted (public surfaces expose JSON APIs only; Edit renders bodies as
  escaped JSON inside `<pre>`).
- **Impact**: Not reachable today. If wired to a route later, `simple_format` invokes Rails' HTML
  safelist sanitizer rather than plain-text escaping, introducing an HTML/UI injection or future
  sanitizer-bypass surface.
- **Proposed remediation**: Delete `app/views/shared/content_entries/` if retired, or replace
  `simple_format` with explicit structured-block rendering and standard ERB escaping before exposing
  any HTML route.

### [Low / Defense-in-Depth] XSS-2: CSP allows bare `:https` in `style-src`, `style-src-elem`, `img-src` and `font-src` (Partially remediated 2026-11-22)

- **Partial resolution (2026-11-22)**: Updated `config/initializers/content_security_policy.rb` to
  remove bare `:https` from `style_src` and `style_src_elem`, admitting `:self` plus the explicit
  `config.asset_host` origin when configured. `img_src` and `font_src` retain `:https` pending
  media/font origin confirmation.

- **Location**: `config/initializers/content_security_policy.rb:46, 50, 67, 74`
- **Observed behavior**: `style_src` and `style_src_elem` allow `:self, :https` (and `img_src` /
  `font_src` allow `:self, :https, :data`), whereas `connect_src` already removed bare `:https`.
- **Impact**: Defense-in-depth gap only (no HTML injection sink was found). If HTML injection were
  introduced later, external stylesheets could be loaded from any HTTPS origin to exfiltrate DOM
  values via CSS selectors.
- **Proposed remediation**: Tighten `style_src`, `style_src_elem`, `font_src` and `img_src` to
  `:self` plus any explicit configured asset host origin.

### [Informational] CSRF-3: `ActionController::API` endpoints (currently fail-closed or JWT-authenticated)

- **Locations**:
  - `app/controllers/edit/org/api/v0/publishing/{entries,publications,archives}_controller.rb:10`
  - `app/controllers/concerns/publishing_authority_api_endpoint.rb:23-26`
  - `app/controllers/edit/org/oidc/closures_controller.rb:8`
- **Observation**: `ClosuresController` authenticates strictly via OP-signed Back-Channel Logout
  JWTs without cookies. The three Publishing API controllers currently fail closed (`503`); when
  enabled, ensure authentication uses `Authorization: Bearer` exclusively and never cookies.

### [Informational] CSRF-4: `VisaCspReportResponseBoundary` middleware references Access/Visa controller names

- **Locations**:
  - `lib/visa_csp_report_response_boundary.rb:4-22`
  - `config/application.rb:160`
- **Observation**: The middleware checks `visa/app/csp_violation_reports` and
  `visa/org/csp_violation_reports` (controller names from Access, not Press's 13 CSP report
  controllers). Align or remove if Press's CSP controllers already guarantee no `Set-Cookie`.

### [Informational] CSRF-5: Mounted engines and non-security cancel route mismatch

- **Locations**:
  - `config/routes/{mission,flipper,blazer,pghero,swagger,coverband}.rb`
  - `app/views/edit/shared/sign_outs/edit.html.erb:12-15` vs `config/routes/edit.rb:69`
- **Observation**: `MissionControl::Jobs` inherits `::ApplicationController` CSRF protection;
  `Flipper::UI` relies on `Rack::Protection::AuthenticityToken` behind fail-closed HTTP Basic Auth;
  `Blazer`/`PgHero`/`Rswag`/`Coverband` are development-only. Separately, the sign-out cancel button
  sends `DELETE` to `sign_out_post_path`, which only defines `only: %i(show new edit create)`.

### [Informational] XSS-3: Development-only `consider_all_requests_local = true`

- **Location**: `config/environments/development.rb:27, 163`
- **Observation**: Explicitly accepted dev-only setting; production sets
  `consider_all_requests_local = false` and excludes `text/html` from `Rack::Deflater`.

## Verified safe baseline controls

- Repository-wide `git grep` confirmed **zero** occurrences of `.html_safe`, `raw(`, `<%==`,
  `render html:`, `render inline:`, `ERB.new`, `javascript_tag`, inline `<script>` tags, or frontend
  DOM XSS sinks (`src/` has no JS/TS files).
- `ApplicationController`, `Edit::Org::ApplicationController`, `Edit::Org::BareController` and all
  12 public `BareController`s declare
  `protect_from_forgery using: :header_or_legacy_token, with: :exception`;
  `forgery_protection_origin_check = true`; CORS is disabled.
- `skip_forgery_protection` is used only in `CspViolationReport` (unauthenticated, rate-limited, 64
  KB bounded telemetry).
- OIDC RP login (`OidcCallback`) enforces signed `state` JWS, single-use session `jti`, `iss`
  comparison, PKCE S256 and ID Token `nonce`; logout requires `POST /sign/out` + CSRF.
- `PublishingMediaUploader` allowlists `image/jpeg`, `image/png`, `image/webp` and `image/gif` only
  (no SVG/HTML) with Shrine `:marcel` content sniffing.

## Coverage limits

- Read-only static code inspection only; `bin/rails test`, `bin/brakeman` and live browser checks
  were not executed.
- Bundled Rails `main` gem source (`ref: 9ba8b1ed`) was not inspected for
  `verified_request_for_forgery_protection?`.
- External services (Access/Visa OP and remote `PublishingAuthorityClient`) are outside this
  repository.
