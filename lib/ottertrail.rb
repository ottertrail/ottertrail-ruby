# frozen_string_literal: true

require "openssl"

require_relative "ottertrail/track"
require_relative "ottertrail/client"
require_relative "ottertrail/version"

# The Ruby SDK for Ottertrail.
module Ottertrail
  SECRET_KEY_VARIABLE = "OTTERTRAIL_SECRET_KEY"
  SECRET_KEY = /\Ask_[0-9a-f]{64}\z/
  MAX_USER_ID = 200
  MAX_SAFE_INTEGER = (2**53) - 1
  # The characters that JavaScript's String.prototype.trim removes, and no others: Ruby's strip
  # removes NUL too, and keeps the Unicode spaces.
  NOT_JS_WHITESPACE = /[^\t\n\v\f\r \u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]/
  CONTROL_OR_SURROGATE = /[\p{Cc}\p{Cs}]/
  private_constant :SECRET_KEY_VARIABLE, :SECRET_KEY, :MAX_USER_ID, :MAX_SAFE_INTEGER,
    :NOT_JS_WHITESPACE, :CONTROL_OR_SURROGATE

  class << self
    # Signs the ID of a signed-in user, so that Ottertrail can trust it.
    #
    # Put the signature in the page beside the ID: in +data-user-signature+ on the tracker's script
    # tag, or as the second argument of +ottertrail.identify(id, signature)+.
    #
    # @param user_id [String, Integer] The user's ID: a string, or an integer from -(2**53 - 1) to
    #   2**53 - 1. It is trimmed, as the tracker trims it.
    # @param secret_key [String, nil] The project's secret key. Defaults to
    #   +ENV["OTTERTRAIL_SECRET_KEY"]+.
    # @return [String] The HMAC-SHA256 of the trimmed ID, as 64 lower-case hex characters.
    # @raise [TypeError] If the ID is not a String or an Integer, or the key is not a String.
    # @raise [ArgumentError] If the ID or the key is not valid.
    def sign_user_id(user_id, secret_key = nil)
      id = clean_user_id(user_id)
      key = clean_secret_key(secret_key.nil? ? ENV[SECRET_KEY_VARIABLE] : secret_key, "sign_user_id")
      OpenSSL::HMAC.hexdigest("SHA256", key, id).force_encoding(Encoding::UTF_8)
    end

    private

    def clean_user_id(user_id)
      text = case user_id
      when String then utf8(user_id, "the user ID")
      when Integer
        unless user_id.between?(-MAX_SAFE_INTEGER, MAX_SAFE_INTEGER)
          raise ArgumentError,
            "Ottertrail: a user ID that is an integer must be a safe integer, from -(2**53 - 1) to 2**53 - 1."
        end
        user_id.to_s
      else
        raise TypeError, "Ottertrail: the user ID must be a string or an integer."
      end
      # The tracker trims the ID before it sends it, so the trimmed text is what the instance checks.
      id = js_trim(text)
      if id.empty? || utf16_length(id, MAX_USER_ID) > MAX_USER_ID
        raise ArgumentError,
          "Ottertrail: the user ID must be 1 to #{MAX_USER_ID} characters after trimming."
      end
      if CONTROL_OR_SURROGATE.match?(id)
        raise ArgumentError,
          "Ottertrail: the user ID must not contain control characters or unpaired surrogates."
      end
      id
    end

    # what: the text's name in the message, such as "the user ID".
    def utf8(text, what)
      converted = (text.encoding == Encoding::UTF_8) ? text : text.encode(Encoding::UTF_8)
      return converted if converted.valid_encoding?

      raise ArgumentError, "Ottertrail: #{what} must be valid UTF-8."
    rescue EncodingError
      raise ArgumentError, "Ottertrail: #{what} must be valid UTF-8."
    end

    # Searches for the first and the last other character, which takes linear time on any input.
    def js_trim(text)
      first = text.index(NOT_JS_WHITESPACE)
      return "" if first.nil?

      text[first..text.rindex(NOT_JS_WHITESPACE)] || ""
    end

    # JavaScript's length: a character above U+FFFF counts 2. Any length above the limit is enough
    # to refuse the text, so a long text is not converted.
    def utf16_length(text, limit)
      return text.length if text.length > limit

      text.encode(Encoding::UTF_16LE).bytesize / 2
    end

    # The messages never include the value: it is a secret.
    def clean_secret_key(secret_key, method)
      if secret_key.nil? || secret_key == ""
        raise ArgumentError,
          "Ottertrail: no secret key. Pass it to Ottertrail.#{method}, or set OTTERTRAIL_SECRET_KEY."
      end
      raise TypeError, "Ottertrail: the secret key must be a string." unless secret_key.is_a?(String)
      # ascii_only? is false for bytes that are not valid, so the match never raises an error that
      # could quote the key.
      return secret_key if secret_key.ascii_only? && SECRET_KEY.match?(secret_key)

      raise ArgumentError,
        "Ottertrail: the secret key is not valid. Use the project's secret key: sk_ followed by 64 lower-case hex characters."
    end
  end
end
