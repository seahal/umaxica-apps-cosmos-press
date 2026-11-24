# frozen_string_literal: true

require "test_helper"

class Edit::Org::Sign::OutsControllerTest < ActionController::TestCase
  self.fixture_table_names = []

  tests Edit::Org::Sign::OutsController

  setup do
    @routes = Rails.application.routes
    @request.host = Rails.configuration.x.boot_config.fetch(:hosts).edit_staff.host
  end

  test "sign-out helpers expose absent local RP state and the current locale" do
    get(:edit)

    assert_response :success
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    assert_equal "strict-origin", response.headers.fetch("Referrer-Policy")
    view = @controller.view_context

    assert_not view.logged_in?
    assert_nil view.current_resource
    assert_nil view.current_session
    assert_nil view.current_session_public_id
    assert_nil view.browser_rp_session_public_id
    assert_not view.browser_rp_authenticated?
    assert_equal I18n.locale.to_s, view.get_language
  end

  test "active sign-out cancellation links to the existing GET home route without revoking the RP session" do
    previous_jwks_clients = OidcOpJwksClient::CLIENTS.dup
    OidcOpJwksClient::CLIENTS.clear
    client = OidcClientRegistry.find!("edit-org-ww")
    issuer = OidcIssuer.for_client(client)
    issuer_id = OidcIssuer.jwt_issuer_id_for_client(client)
    jwks_uri = OidcIssuer.jwks_uri("operator").to_s
    OidcOpJwksClient::CLIENTS[jwks_uri] = OidcOpJwksClient.new(
      jwks_uri:, fetcher: -> { JitSecurityJwtRegistry.jwks_for(issuer_id).deep_stringify_keys },
    )
    sid = SecureRandom.urlsafe_base64(24)
    subject = "operator:cancel-route-test"
    local_session = RpCallbackCommitter.call(
      cell: RpCellBinding.fetch("rp_edit_org"), issuer:, subject:, sid:,
      absolute_expires_at: 1.hour.from_now,
    ).session
    now = Time.current.to_i
    access_token = JitSecurityJwtKeyring.encode(
      { "iss" => issuer,
        "sub" => subject,
        "aud" => [client.aud],
        "client_id" => client.client_id,
        "sid" => sid,
        "jti" => SecureRandom.uuid,
        "scope" => "openid profile",
        "iat" => now,
        "nbf" => now,
        "exp" => now + 600,
        AuthenticationContextValue::CLAIM => "normal", },
      typ: "at+jwt", issuer_id:,
    )
    cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE] = access_token
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = local_session.public_id

    get(:edit)

    assert_response :success
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    assert_equal "strict-origin", response.headers.fetch("Referrer-Policy")
    assert_select "a[href='/']", text: I18n.t("actions.cancel")
    route = Rails.application.routes.recognize_path("https://#{@request.host}/", method: :get)

    assert_equal "edit/org/roots", route.fetch(:controller)
    assert_equal "index", route.fetch(:action)
    assert_nil local_session.reload.revoked_at
  ensure
    OidcOpJwksClient::CLIENTS.clear
    previous_jwks_clients&.each { |key, value| OidcOpJwksClient::CLIENTS[key] = value }
  end
end
