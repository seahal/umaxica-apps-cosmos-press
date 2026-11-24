# typed: false
# frozen_string_literal: true

require "test_helper"

class TrustedForwardedHeadersTest < ActiveSupport::TestCase
  test "removes forwarding headers supplied by an untrusted direct peer" do
    app = ->(env) { [200, {}, [TrustedForwardedHeaders::FORWARDED_HEADER_KEYS.select { |key| env.key?(key) }.join(",")]] }
    middleware = TrustedForwardedHeaders.new(app, trusted_proxies: [IPAddr.new("10.0.0.0/8")])
    env = Rack::MockRequest.env_for(
      "http://example.test/",
      "REMOTE_ADDR" => "198.51.100.7",
      "HTTP_X_FORWARDED_FOR" => "203.0.113.99",
      "HTTP_FORWARDED" => "for=203.0.113.99",
      "HTTP_X_FORWARDED_HOST" => "forged.example.test",
      "HTTP_X_FORWARDED_PORT" => "443",
      "HTTP_X_FORWARDED_PROTO" => "https",
      "HTTP_CF_CONNECTING_IP" => "203.0.113.99",
    )

    _status, _headers, body = middleware.call(env)

    assert_equal [""], body
    remaining_headers = TrustedForwardedHeaders::FORWARDED_HEADER_KEYS.select { |key| env.key?(key) }

    assert_empty remaining_headers
  end

  test "preserves forwarding headers supplied by a trusted proxy" do
    app = ->(env) { [200, {}, [TrustedForwardedHeaders::FORWARDED_HEADER_KEYS.select { |key| env.key?(key) }.join(",")]] }
    middleware = TrustedForwardedHeaders.new(app, trusted_proxies: [IPAddr.new("10.0.0.0/8")])
    env = Rack::MockRequest.env_for(
      "http://example.test/",
      "REMOTE_ADDR" => "10.1.2.3",
      "HTTP_X_FORWARDED_FOR" => "203.0.113.99",
      "HTTP_FORWARDED" => "for=203.0.113.99",
      "HTTP_X_FORWARDED_HOST" => "example.test",
      "HTTP_X_FORWARDED_PORT" => "443",
      "HTTP_X_FORWARDED_PROTO" => "https",
      "HTTP_CF_CONNECTING_IP" => "203.0.113.99",
    )

    _status, _headers, body = middleware.call(env)

    assert_equal [TrustedForwardedHeaders::FORWARDED_HEADER_KEYS.join(",")], body
    present_headers = TrustedForwardedHeaders::FORWARDED_HEADER_KEYS.select { |key| env.key?(key) }

    assert_equal TrustedForwardedHeaders::FORWARDED_HEADER_KEYS, present_headers
  end

  # `IPAddr.new` raises on anything that is not an address, and the rescue answers `false`. A peer
  # this middleware cannot even parse is the one case where trusting the headers would be worst:
  # it is not a proxy in the allowlist, so its forwarding headers are attacker-controlled input.
  test "a peer address that cannot be parsed is untrusted and its forwarding headers are stripped" do
    app = ->(env) { [200, {}, [env.fetch("HTTP_X_FORWARDED_FOR", "missing")]] }
    middleware = TrustedForwardedHeaders.new(app, trusted_proxies: [IPAddr.new("10.0.0.0/8")])

    ["not-an-address", "", "10.0.0.999"].each do |peer|
      env = Rack::MockRequest.env_for(
        "http://example.test/",
        "REMOTE_ADDR" => peer,
        "HTTP_X_FORWARDED_FOR" => "203.0.113.99",
        "HTTP_CF_CONNECTING_IP" => "203.0.113.99",
      )

      _status, _headers, body = middleware.call(env)

      assert_equal ["missing"], body, "#{peer.inspect} must not be treated as a trusted proxy"
      assert_not env.key?("HTTP_CF_CONNECTING_IP")
    end
  end
end
