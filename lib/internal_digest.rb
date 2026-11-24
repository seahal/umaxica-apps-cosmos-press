# typed: false
# frozen_string_literal: true

require "openssl"

module InternalDigest
  ALGORITHM = "SHA3-256"

  module_function

  def new_digest
    OpenSSL::Digest.new(ALGORITHM)
  end

  def digest(value)
    OpenSSL::Digest.digest(ALGORITHM, value.to_s)
  end

  def hexdigest(value)
    OpenSSL::Digest.hexdigest(ALGORITHM, value.to_s)
  end

  def hmac_hexdigest(key, value)
    OpenSSL::HMAC.hexdigest(ALGORITHM, key, value.to_s)
  end
end
