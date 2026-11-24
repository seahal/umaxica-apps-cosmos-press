# typed: false
# frozen_string_literal: true

require "test_helper"
# require "helpers/global_test_support"
require "jit_session_cookie_config"

module Jit
  class SessionCookieConfigTest < ActiveSupport::TestCase
    # --- cookie_key ---

    test "cookie_key returns __Host-session when force_secure is true" do
      assert_equal "__Host-session", JitSessionCookieConfig.cookie_key(force_secure: true)
    end

    test "cookie_key returns session when force_secure is false" do
      assert_equal "session", JitSessionCookieConfig.cookie_key(force_secure: false)
    end

    # --- force_secure? in production ---

    test "force_secure is true in production" do
      env = ActiveSupport::EnvironmentInquirer.new("production")

      assert JitSessionCookieConfig.force_secure?(rails_env: env)
    end

    # --- force_secure? in test ---

    test "force_secure is false in test" do
      env = ActiveSupport::EnvironmentInquirer.new("test")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV.delete("FORCE_SECURE_COOKIES")

      assert_not JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    # --- force_secure? in development ---

    test "force_secure is false in development" do
      env = ActiveSupport::EnvironmentInquirer.new("development")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV.delete("FORCE_SECURE_COOKIES")

      assert_not JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    # --- FORCE_SECURE_COOKIES env var ---

    test "force_secure is true when FORCE_SECURE_COOKIES=1 in development" do
      env = ActiveSupport::EnvironmentInquirer.new("development")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV["FORCE_SECURE_COOKIES"] = "1"

      assert JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    test "force_secure is true when FORCE_SECURE_COOKIES=1 in test" do
      env = ActiveSupport::EnvironmentInquirer.new("test")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV["FORCE_SECURE_COOKIES"] = "1"

      assert JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    # --- non-local environment defaults ---

    test "force_secure remains true in production when the override is 0" do
      env = ActiveSupport::EnvironmentInquirer.new("production")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV["FORCE_SECURE_COOKIES"] = "0"

      assert JitSessionCookieConfig.force_secure?(rails_env: env),
             "production remains secure when the local override is disabled"
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    test "force_secure is true outside development and test without env override" do
      env = ActiveSupport::EnvironmentInquirer.new("staging")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV.delete("FORCE_SECURE_COOKIES")

      assert JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    test "force_secure remains true in staging when the override is 0" do
      env = ActiveSupport::EnvironmentInquirer.new("staging")
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV["FORCE_SECURE_COOKIES"] = "0"

      assert JitSessionCookieConfig.force_secure?(rails_env: env)
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end

    test "force_secure rejects an unsupported override" do
      previous_override = ENV["FORCE_SECURE_COOKIES"]
      ENV["FORCE_SECURE_COOKIES"] = "true"

      error =
        assert_raises(ArgumentError) do
          JitSessionCookieConfig.force_secure?(rails_env: ActiveSupport::EnvironmentInquirer.new("test"))
        end

      assert_equal "FORCE_SECURE_COOKIES must be 0 or 1", error.message
    ensure
      if previous_override.nil?
        ENV.delete("FORCE_SECURE_COOKIES")
      else
        ENV["FORCE_SECURE_COOKIES"] = previous_override
      end
    end
  end
end
