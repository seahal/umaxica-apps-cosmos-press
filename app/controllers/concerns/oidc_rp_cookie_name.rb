# typed: false
# frozen_string_literal: true

module OidcRpCookieName
  HOST_COOKIE_PREFIX = "__Host-"
  ACCESS_BASENAME = "rp-access"
  REFRESH_BASENAME = "rp-refresh"
  # Opaque local session handle of an RP cell (R5-WU17); never a credential by itself.
  SESSION_BASENAME = "rp-session"

  module_function

  def access(force_secure: JitSessionCookieConfig.force_secure?)
    with_host_prefix(ACCESS_BASENAME, force_secure: force_secure)
  end

  def refresh(force_secure: JitSessionCookieConfig.force_secure?)
    with_host_prefix(REFRESH_BASENAME, force_secure: force_secure)
  end

  def session(force_secure: JitSessionCookieConfig.force_secure?)
    with_host_prefix(SESSION_BASENAME, force_secure: force_secure)
  end

  def with_host_prefix(basename, force_secure:)
    force_secure ? "#{HOST_COOKIE_PREFIX}#{basename}" : basename
  end
end
