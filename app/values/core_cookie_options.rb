# typed: false
# frozen_string_literal: true

# Every cookie is host-only (D-58, D-115): no `Domain` and no `Partitioned` attribute.
require Rails.root.join("lib/jit_session_cookie_config").to_s

module CoreCookieOptions
  module_function

  def for(same_site: nil, expires: nil, httponly: true, path: nil)
    options = {
      httponly: httponly,
      secure: JitSessionCookieConfig.force_secure?,
    }
    options[:same_site] = same_site if same_site
    options[:expires] = expires if expires
    options[:path] = path if path
    options
  end
end
