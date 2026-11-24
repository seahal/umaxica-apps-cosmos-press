# typed: false
# frozen_string_literal: true

require "test_helper"

class MiddlewareOrderTest < ActionDispatch::IntegrationTest
  HOST = ENV.fetch("PRIVATE_DOCS_SERVICE_URL")

  test "trusted forwarded header filtering is outermost and request bodies are bounded before method override" do
    middleware_classes = Rails.application.middleware.map(&:klass)
    trusted_index = middleware_classes.index(TrustedForwardedHeaders)
    body_limit_index = middleware_classes.index(RequestBodySizeLimit)
    method_override_index = middleware_classes.index(Rack::MethodOverride)

    assert_equal 0, trusted_index
    assert_operator body_limit_index, :<, method_override_index
    assert_operator trusted_index, :<, middleware_classes.index(CredentialDeletionFinalizer)

    [ActionDispatch::HostAuthorization, ActionDispatch::AssumeSSL, ActionDispatch::SSL].each do |middleware|
      index = middleware_classes.index(middleware)
      assert_operator trusted_index, :<, index if index
    end
  end

  test "health probes remain reachable through the middleware stack" do
    host! HOST
    https!

    %w(/health/liveness /health/readiness /health/startup).each do |path|
      get path

      assert_includes [200, 503], response.status, "#{path} must reach its health endpoint"
      assert_equal "text/plain", response.media_type, path
      assert_includes ["ok\n", "unavailable\n"], response.body, path
    end
  end
end
