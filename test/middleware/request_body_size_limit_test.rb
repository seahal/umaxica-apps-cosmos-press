# typed: false
# frozen_string_literal: true

require "test_helper"

class RequestBodySizeLimitTest < ActiveSupport::TestCase
  test "allows a JSON body below the configured boundary and preserves it for Rails" do
    body = "x" * (RequestBodySizeLimit::MAX_JSON_BODY_BYTES - 1)
    received = nil
    app =
      lambda do |env|
        received = env.fetch("rack.input").read
        [200, { "content-type" => "application/json" }, ["{}"]]
      end
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => body.bytesize.to_s,
      "action_dispatch.request_id" => "request-body-limit-test",
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 200, status
    assert_equal body, received
  end

  test "allows a JSON body at the configured boundary and preserves it for Rails" do
    body = "x" * RequestBodySizeLimit::MAX_JSON_BODY_BYTES
    received = nil
    app =
      lambda do |env|
        received = env.fetch("rack.input").read
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => body.bytesize.to_s,
      "action_dispatch.request_id" => "request-body-limit-test",
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 200, status
    assert_equal body, received
  end

  test "rejects a JSON body above the boundary before the downstream app reads it" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    body = "x" * (RequestBodySizeLimit::MAX_JSON_BODY_BYTES + 1)
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => body.bytesize.to_s,
      "action_dispatch.request_id" => "request-body-limit-test",
    )

    status, headers, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 413, status
    assert_equal "application/problem+json", headers.fetch("Content-Type")
    assert_not called
  end

  test "rejects a chunked JSON body above the boundary without trusting Content-Length" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    body = "x" * (RequestBodySizeLimit::MAX_JSON_BODY_BYTES + 1)
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/json",
      "action_dispatch.request_id" => "request-body-limit-test",
    )
    env["HTTP_TRANSFER_ENCODING"] = "chunked"

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 413, status
    assert_not called
  end

  test "allows a URL-encoded form body below the configured boundary" do
    body = "x" * (RequestBodySizeLimit::MAX_FORM_BODY_BYTES - 1)
    received = nil
    app =
      lambda do |env|
        received = env.fetch("rack.input").read
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/edit/sign/in",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/x-www-form-urlencoded",
      "CONTENT_LENGTH" => body.bytesize.to_s,
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 200, status
    assert_equal body, received
  end

  test "allows a URL-encoded form body at the configured boundary" do
    body = "x" * RequestBodySizeLimit::MAX_FORM_BODY_BYTES
    received = nil
    app =
      lambda do |env|
        received = env.fetch("rack.input").read
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/edit/sign/in",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/x-www-form-urlencoded",
      "CONTENT_LENGTH" => body.bytesize.to_s,
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 200, status
    assert_equal body, received
  end

  test "rejects a URL-encoded form body above the configured boundary" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    body = "x" * (RequestBodySizeLimit::MAX_FORM_BODY_BYTES + 1)
    env = Rack::MockRequest.env_for(
      "/edit/sign/in",
      :method => "POST",
      :input => StringIO.new(body),
      "CONTENT_TYPE" => "application/x-www-form-urlencoded",
      "CONTENT_LENGTH" => body.bytesize.to_s,
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 413, status
    assert_not called
  end

  test "normalizes trailing and repeated slashes before passing a form request downstream" do
    received_path = nil
    app =
      lambda do |env|
        received_path = env.fetch("PATH_INFO")
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/",
      :method => "POST",
      :input => StringIO.new("probe=1"),
      "CONTENT_TYPE" => "application/x-www-form-urlencoded",
      "CONTENT_LENGTH" => "7",
    )
    env["PATH_INFO"] = "//health//liveness/"

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 200, status
    assert_equal "/health/liveness", received_path
  end

  test "rejects compressed JSON rather than applying the limit to an unsupported encoding" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new("compressed"),
      "CONTENT_TYPE" => "application/json",
      "HTTP_CONTENT_ENCODING" => "gzip",
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 415, status
    assert_not called
  end

  test "rejects a malformed JSON Content-Length before reading the body" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new("{}"),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => "not-a-length",
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 400, status
    assert_not called
  end

  test "rejects a negative JSON Content-Length before reading the body" do
    called = false
    app =
      lambda do |_env|
        called = true
        [200, {}, [""]]
      end
    env = Rack::MockRequest.env_for(
      "/api/v0/test",
      :method => "POST",
      :input => StringIO.new("{}"),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => "-1",
    )

    status, = RequestBodySizeLimit.new(app).call(env)

    assert_equal 400, status
    assert_not called
  end
end
