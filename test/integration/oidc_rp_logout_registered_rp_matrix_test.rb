# frozen_string_literal: true

require "test_helper"

class OidcRpLogoutRegisteredRpMatrixTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    host! ENV.fetch("PUBLIC_EDIT_STAFF_URL")
    https!
  end

  test "Edit clears local credentials and hands off to external no-hint logout" do
    as_rp_cell("edit-org-ww") do
      install_rp_cell_operator_jwks_client!
      _tokens, _payload, local_session = sign_in_edit_rp
      unavailable = OidcOpRevocationClient::Result.new(outcome: :network_unavailable)
      OidcOpRevocationClient.stub(:revoke, ->(**) { unavailable }) do
        post "/sign/out?ri=jp"
      end

      assert_response :see_other
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      query = Rack::Utils.parse_nested_query(URI.parse(response.location).query.to_s)
      client = OidcClientRegistry.find!("edit-org-ww")

      assert_equal OidcIssuer.host_for_client(client), URI.parse(response.location).host
      assert_equal "/oidc/logout", URI.parse(response.location).path
      assert_equal client.client_id, query.fetch("client_id")
      assert_not query.key?("id_token_hint")
      assert_not query.key?("logout_challenge")
      assert_predicate query.fetch("state"), :present?
      assert_empty cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE].to_s
      assert_empty cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE].to_s
      assert_predicate local_session.reload.revoked_at, :present?

      callback = URI.parse(query.fetch("post_logout_redirect_uri"))
      callback.query = Rack::Utils.parse_nested_query(callback.query).merge("state" => query.fetch("state")).to_query
      writes = []
      observer =
        ->(_name, _start, _finish, _id, payload) do
          writes << payload.fetch(:sql) if payload.fetch(:sql).match?(/\A\s*(INSERT|UPDATE|DELETE)\b/i)
        end
      ActiveSupport::Notifications.subscribed(observer, "sql.active_record") { get callback.request_uri }

      assert_empty writes, "logout completion must not write database records"
      assert_includes [200, 303], response.status
      follow_redirect! while response.redirect?

      assert_includes response.headers.fetch("Clear-Site-Data"), '"storage"'
      assert_includes response.headers.fetch("Clear-Site-Data"), '"cache"'
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      get callback.request_uri

      assert_response :not_found
    end
  end

  test "an old return refuses a wrong state and cannot disrupt a new RP session" do
    as_rp_cell("edit-org-ww") do
      install_rp_cell_operator_jwks_client!
      sign_in_edit_rp(subject: "operator:old-external-subject")
      unavailable = OidcOpRevocationClient::Result.new(outcome: :network_unavailable)
      OidcOpRevocationClient.stub(:revoke, ->(**) { unavailable }) do
        post "/sign/out?ri=jp"
      end

      assert_response :see_other
      query = Rack::Utils.parse_nested_query(URI.parse(response.location).query.to_s)
      callback = URI.parse(query.fetch("post_logout_redirect_uri"))
      callback_query = Rack::Utils.parse_nested_query(callback.query.to_s)
      callback.query = callback_query.merge("state" => "wrong-state").to_query
      get callback.request_uri

      assert_response :not_found

      _tokens, _payload, new_session = sign_in_edit_rp(subject: "operator:new-external-subject")
      access_before = cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE]
      refresh_before = cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE]
      local_before = cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      callback.query = callback_query.merge("state" => query.fetch("state")).to_query
      get callback.request_uri

      assert_response :not_found
      assert_equal access_before, cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE]
      assert_equal refresh_before, cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE]
      assert_equal local_before, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_nil new_session.reload.revoked_at
    end
  end
end

class OidcRpLogoutWithoutAccessCookieTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    host!(Rails.configuration.x.boot_config.fetch(:hosts).edit_staff.host)
    https!
    @cell = RpCellBinding.fetch("rp_edit_org")
    @client = OidcClientRegistry.find!("edit-org-ww")
    @issuer = OidcIssuer.for_client(@client)
    @sid = SecureRandom.urlsafe_base64(24)
    @refresh_token = "#{@sid}.#{SecureRandom.urlsafe_base64(32)}"
    @local_session = RpCallbackCommitter.call(
      cell: @cell, issuer: @issuer, subject: "operator:logout-without-access", sid: @sid,
      absolute_expires_at: 1.hour.from_now,
    ).session

    @previous_runtime_environment =
      %w(UMAXICA_RUNTIME_ROLE UMAXICA_RP_BROWSER_ADMISSION).index_with { |name| ENV[name] }
    ENV["UMAXICA_RUNTIME_ROLE"] = "#{@cell.connection.tr("_", "-")}-#{@cell.region}"
    ENV["UMAXICA_RP_BROWSER_ADMISSION"] = "open"

    @previous_jwks_clients = OidcOpJwksClient::CLIENTS.dup
    OidcOpJwksClient::CLIENTS.clear
    issuer_id = OidcIssuer.jwt_issuer_id_for_resource_type("operator")
    jwks_uri = OidcIssuer.jwks_uri("operator").to_s
    OidcOpJwksClient::CLIENTS[jwks_uri] = OidcOpJwksClient.new(
      jwks_uri:, fetcher: -> { JitSecurityJwtRegistry.jwks_for(issuer_id).deep_stringify_keys },
    )

    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = @local_session.public_id
    cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE] = @refresh_token
  end

  teardown do
    OidcOpJwksClient::CLIENTS.clear
    @previous_jwks_clients.each { |key, value| OidcOpJwksClient::CLIENTS[key] = value }
    @previous_runtime_environment.each do |name, value|
      value.nil? ? ENV.delete(name) : ENV[name] = value
    end
  end

  test "missing access cookie uses the bound local session and refresh credential to finish sign-out" do
    cookies.delete(OidcRpBrowserCredentialContract::ACCESS_COOKIE)
    calls = []
    unavailable = OidcOpRevocationClient::Result.new(outcome: :network_unavailable)
    OidcOpRevocationClient.stub(
      :revoke, ->(**arguments) {
        calls << [arguments.fetch(:token), @local_session.reload.revoked_at.present?]
        unavailable
      },
    ) do
      post "/sign/out?ri=jp"
    end

    assert_response :see_other
    assert_equal [[@refresh_token, true]], calls
    assert_predicate @local_session.reload.revoked_at, :present?
    assert_empty cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE].to_s
    assert_empty cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE].to_s
    assert_empty cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE].to_s
  end

  test "expired access cookie uses the bound local session and refresh credential to finish sign-out" do
    now = Time.current.to_i
    issuer_id = OidcIssuer.jwt_issuer_id_for_client(@client)
    access_token = JitSecurityJwtKeyring.encode(
      { "iss" => @issuer,
        "sub" => "operator:logout-without-access",
        "aud" => [@client.aud],
        "client_id" => @client.client_id,
        "sid" => @sid,
        "jti" => SecureRandom.uuid,
        "scope" => "openid profile",
        "iat" => now - 360,
        "nbf" => now - 360,
        "exp" => now - 60,
        AuthenticationContextValue::CLAIM => "normal", },
      typ: "at+jwt", issuer_id:,
    )
    cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE] = access_token
    calls = []
    unavailable = OidcOpRevocationClient::Result.new(outcome: :network_unavailable)
    OidcOpRevocationClient.stub(
      :revoke, ->(**arguments) {
        calls << [arguments.fetch(:token), @local_session.reload.revoked_at.present?]
        unavailable
      },
    ) do
      post "/sign/out?ri=jp"
    end

    assert_response :see_other
    assert_equal [[@refresh_token, true]], calls
    assert_predicate @local_session.reload.revoked_at, :present?
    assert_empty cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE].to_s
    assert_empty cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE].to_s
    assert_empty cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE].to_s
  end

  test "an unbound refresh credential cannot authorize logout without an access cookie" do
    cookies.delete(OidcRpBrowserCredentialContract::ACCESS_COOKIE)
    cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE] =
      "#{SecureRandom.urlsafe_base64(24)}.#{SecureRandom.urlsafe_base64(32)}"
    OidcOpRevocationClient.stub(:revoke, ->(**) { flunk("unbound refresh credential must not reach revocation") }) do
      post "/sign/out?ri=jp"
    end

    assert_response :unauthorized
    assert_nil @local_session.reload.revoked_at
  end
end
