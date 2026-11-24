# typed: false
# frozen_string_literal: true

require "test_helper"
# require "helpers/global_test_support"

class CoreCookieOptionsTest < ActiveSupport::TestCase
  test "for returns httponly and secure options" do
    options = CoreCookieOptions.for

    assert options[:httponly]
    assert_equal JitSessionCookieConfig.force_secure?, options[:secure]
  end

  test "for includes same_site when provided" do
    options = CoreCookieOptions.for(same_site: :strict)

    assert_equal :strict, options[:same_site]
  end

  test "for includes expires when provided" do
    expires = 1.hour.from_now

    options = CoreCookieOptions.for(expires: expires)

    assert_equal expires, options[:expires]
  end

  test "for includes path when provided" do
    options = CoreCookieOptions.for(path: "/api")

    assert_equal "/api", options[:path]
  end

  test "for includes same_site lax when provided" do
    options = CoreCookieOptions.for(same_site: :lax)

    assert_equal :lax, options[:same_site]
  end

  test "for includes expires one year when provided" do
    expires = 1.year.from_now

    options = CoreCookieOptions.for(expires: expires)

    assert_equal expires, options[:expires]
  end

  test "for includes path accounts when provided" do
    options = CoreCookieOptions.for(path: "/accounts")

    assert_equal "/accounts", options[:path]
  end

  test "no environment sets a Domain or Partitioned attribute (D-58, D-115)" do
    %w(development test production).each do |name|
      Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new(name)) do
        options = CoreCookieOptions.for(same_site: :strict, path: "/")

        assert_not options.key?(:domain), name
        assert_not options.key?(:partitioned), name
        assert_equal JitSessionCookieConfig.force_secure?, options.fetch(:secure), name
      end
    end
  end

  test "staging cookies use the same secure predicate as prefixed cookie names" do
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("staging")) do
      options = CoreCookieOptions.for

      assert_equal JitSessionCookieConfig.force_secure?, options.fetch(:secure)
      assert options.fetch(:secure)
    end
  end
end
