# typed: false
# frozen_string_literal: true

require "test_helper"
require "ripper"

module Security
  module Invariants
    class HostCookieContractInvariantTest < ActiveSupport::TestCase
      self.fixture_table_names = []

      test "credential cookie names are only literal in their naming helpers" do
        naming_helpers = %w(
          app/controllers/concerns/oidc_rp_cookie_name.rb
          lib/jit_session_cookie_config.rb
        )
        basenames = %w(
          auth_sid auth_access auth_refresh auth_dbsc session
          rp-access rp-refresh rp-session
          preference_access preference_refresh preference_dbsc
        )
        credential_cookie_names = basenames + basenames.flat_map do |basename|
          ["__Host-#{basename}", "__Secure-#{basename}"]
        end
        offenders = []

        Rails.root.glob("{app,config,lib}/**/*.rb").each do |path|
          relative_path = path.relative_path_from(Rails.root).to_s
          next if naming_helpers.include?(relative_path)

          source = File.read(path)
          Ripper.lex(source).each do |(position, event, literal, _state)|
            next unless event == :on_tstring_content && credential_cookie_names.include?(literal)

            line_number = position.fetch(0)
            line = source.lines.fetch(line_number - 1)
            # This is a digest domain label, not a cookie name.
            next if relative_path == "app/lib/step_up_observability_digest.rb" &&
              line.match?(/reference\("session",\s*session_public_id\)/)

            offenders << "#{relative_path}:#{line_number}: #{literal.inspect}"
          end
        end

        assert_empty offenders, "Credential cookie names must come from naming helpers:\n#{offenders.join("\n")}"
      end

      test "prefixed cookie writers do not set Domain or a non-root Path" do
        cookie_option_paths = %w(
          app/values/core_cookie_options.rb
          app/controllers/concerns/browser_rp_authentication.rb
          app/controllers/concerns/oidc_callback.rb
          app/controllers/concerns/oidc_rp_logout_launcher.rb
          app/controllers/concerns/rp_cell_local_session.rb
          app/services/oidc_rp_browser_credential_contract.rb
          config/initializers/session_store.rb
          lib/jit_session_cookie_config.rb
        )
        offenders = []
        cookie_option_sources = cookie_option_paths.map { |relative_path| Rails.root.join(relative_path) }

        Rails.root.glob("{app,config,lib}/**/*.rb").each do |path|
          source = File.read(path)
          next unless source.include?("OidcRpBrowserCredentialContract::") ||
            source.include?("JitSessionCookieConfig") || source.include?("OidcRpCookieName.")

          cookie_option_sources << path
        end

        cookie_option_paths.each do |relative_path|
          assert_predicate Rails.root.join(relative_path), :file?,
                           "Cookie option source must remain covered: #{relative_path}"
        end

        cookie_option_sources.uniq.each do |path|
          relative_path = path.relative_path_from(Rails.root).to_s
          source = File.read(path)

          source.lines.each_with_index do |line, index|
            if line.match?(/\bdomain\s*:/i)
              offenders << "#{relative_path}:#{index + 1}: Domain option"
            end

            line.scan(/\bpath\s*:\s*(?:"[^"]*"|'[^']*'|[^,\s)]+)/).each do |path_option|
              # The generic helper's nil argument omits Path; its cookie call sites are also scanned.
              next if relative_path == "app/values/core_cookie_options.rb" && path_option == "path: nil"
              next if path_option.match?(/\bpath\s*:\s*["']\/["']/)

              offenders << "#{relative_path}:#{index + 1}: #{path_option}"
            end
          end
        end

        assert_empty offenders, "Prefixed cookie options must be host-only with Path=/:\n#{offenders.join("\n")}"
      end
    end
  end
end
