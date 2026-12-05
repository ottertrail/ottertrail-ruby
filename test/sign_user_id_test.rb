# frozen_string_literal: true

require "test_helper"

class SignUserIdTest < Minitest::Test
  KEY = "sk_#{"0123456789abcdef" * 4}"
  SIGNATURE_42 = "f9ce1dc62773e0138b4971fbc75acaf0986230df854d6e38a0f2758850c4cb87"
  VARIABLE = "OTTERTRAIL_SECRET_KEY"

  # Every character that JavaScript's String.prototype.trim removes.
  JS_WHITESPACE = [
    "\t", "\n", "\v", "\f", "\r", " ", "\u00A0", "\u1680",
    *(0x2000..0x200A).map { |code| code.chr(Encoding::UTF_8) },
    "\u2028", "\u2029", "\u202F", "\u205F", "\u3000", "\uFEFF"
  ].freeze

  LENGTH_MESSAGE = "Ottertrail: the user ID must be 1 to 200 characters after trimming."
  CONTROL_MESSAGE =
    "Ottertrail: the user ID must not contain control characters or unpaired surrogates."
  UTF8_MESSAGE = "Ottertrail: the user ID must be valid UTF-8."
  TYPE_MESSAGE = "Ottertrail: the user ID must be a string or an integer."
  INTEGER_MESSAGE =
    "Ottertrail: a user ID that is an integer must be a safe integer, from -(2**53 - 1) to 2**53 - 1."
  NO_KEY_MESSAGE =
    "Ottertrail: no secret key. Pass it to Ottertrail.sign_user_id, or set OTTERTRAIL_SECRET_KEY."
  INVALID_KEY_MESSAGE =
    "Ottertrail: the secret key is not valid. Use the project's secret key: sk_ followed by 64 lower-case hex characters."

  def setup
    @saved_key = ENV.fetch(VARIABLE, nil)
    ENV.delete(VARIABLE)
  end

  def teardown
    ENV[VARIABLE] = @saved_key
  end

  def sign(user_id, secret_key = KEY)
    Ottertrail.sign_user_id(user_id, secret_key)
  end

  def assert_refused(error_class, message, user_id, secret_key = KEY)
    error = assert_raises(error_class) { Ottertrail.sign_user_id(user_id, secret_key) }
    if message.is_a?(Regexp)
      assert_match message, error.message
    else
      assert_equal message, error.message
    end
    error
  end

  # Compares bytes, so that a key in any encoding can be looked for.
  def refute_shows_key(error, key)
    texts = [
      error.message, error.to_s, error.inspect,
      error.full_message(highlight: false), error.detailed_message(highlight: false),
      *error.backtrace
    ]
    secrets = [key.b.strip, key.b[3, 17]].reject { |secret| secret.nil? || secret.empty? }
    texts.each do |text|
      secrets.each { |secret| refute_includes text.b, secret }
    end
  end

  # Test vectors

  def test_vectors
    assert_equal SIGNATURE_42, sign("42")
    assert_equal "4a1777f1ad4fb8ee4b44e04b5081e89d8c75aabca731fa56ac80f0c2151f73f4",
      sign("user@example.com")
    assert_equal "2f8475f9513fbc564fd2780ed4a1b2d78af6c8ea0a549112310cdc2a87914982", sign("Zoë 🦦")
  end

  def test_an_integer_is_signed_as_its_text
    assert_equal SIGNATURE_42, sign(42)
  end

  def test_the_id_is_trimmed_first
    assert_equal SIGNATURE_42, sign("  42 ")
    assert_equal SIGNATURE_42, sign("\t42\n")
    assert_equal SIGNATURE_42, sign(" \u3000\uFEFF42 \t")
  end

  def test_trims_every_character_that_javascript_trims
    JS_WHITESPACE.each do |space|
      assert_equal SIGNATURE_42, sign("#{space}42#{space}"), "U+%04X" % space.ord
    end
    assert_equal SIGNATURE_42, sign("#{JS_WHITESPACE.join}42#{JS_WHITESPACE.join}")
  end

  def test_returns_lower_case_hex_in_utf8
    signature = sign("42")
    assert_match(/\A[0-9a-f]{64}\z/, signature)
    assert_equal Encoding::UTF_8, signature.encoding
  end

  # The trim

  def test_keeps_characters_that_javascript_does_not_trim
    # Zero width space and Mongolian vowel separator: format characters, signed as they are.
    # The signatures were made with ottertrail-js.
    assert_equal "9ad3a21c3a42624136486c706c4795fe93751310167443c5b869cda06a648d81", sign("\u200B42")
    assert_equal "51a11009051156fea999044bcfe29239a35329cff0160236385089e4e4d16b12", sign("\u180E42")
    # Ruby's strip removes NUL, and Unicode counts U+0085 as space: both are controls.
    ["42\u0000", "\u000042", "\u008542", "42\u0085"].each do |user_id|
      assert_refused ArgumentError, CONTROL_MESSAGE, user_id
    end
  end

  def test_does_not_change_the_string_it_is_given
    user_id = +" 42 "
    sign(user_id)
    assert_equal " 42 ", user_id
    assert_predicate " 42 ", :frozen?
    assert_equal SIGNATURE_42, sign(" 42 ")
  end

  # Length

  def test_accepts_200_characters_and_refuses_201
    assert_match(/\A[0-9a-f]{64}\z/, sign("a" * 200))
    assert_refused ArgumentError, LENGTH_MESSAGE, "a" * 201
  end

  def test_counts_utf16_code_units
    assert_match(/\A[0-9a-f]{64}\z/, sign("🦦" * 100))
    assert_refused ArgumentError, LENGTH_MESSAGE, "#{"🦦" * 100}a"
    assert_refused ArgumentError, LENGTH_MESSAGE, "🦦" * 101
  end

  def test_counts_the_length_after_trimming
    assert_equal sign("a" * 200), sign(" #{"a" * 200} ")
  end

  def test_refuses_a_long_id
    assert_refused ArgumentError, LENGTH_MESSAGE, "a" * 100_000
  end

  def test_refuses_an_empty_id
    ["", "   ", "\n\t", "\u3000\uFEFF"].each do |user_id|
      assert_refused ArgumentError, LENGTH_MESSAGE, user_id
    end
  end

  # Controls and encodings

  def test_refuses_control_characters
    ["a\u0000b", "a\nb", "a\u007Fb", "a\u0080b", "a\u009Fb"].each do |user_id|
      assert_refused ArgumentError, CONTROL_MESSAGE, user_id
    end
  end

  def test_refuses_invalid_utf8
    ["\xFF", "a\xC3", "\xC0\xAF"].each do |user_id|
      assert_refused ArgumentError, UTF8_MESSAGE, user_id.dup.force_encoding(Encoding::UTF_8)
    end
  end

  # A valid UTF-8 string cannot hold a surrogate: these are the ways one can arrive.
  def test_refuses_surrogates
    assert_refused ArgumentError, UTF8_MESSAGE, (+"a\xED\xA0\xBDb").force_encoding(Encoding::UTF_8)
    assert_refused ArgumentError, UTF8_MESSAGE, (+"a\x00\x3D\xD8").force_encoding(Encoding::UTF_16LE)
    assert_refused ArgumentError, UTF8_MESSAGE, (+"\xA6\xDC").force_encoding(Encoding::UTF_16LE)
  end

  def test_converts_other_encodings_to_utf8
    assert_equal sign("Zoë 🦦"), sign("Zoë 🦦".encode(Encoding::UTF_16LE))
    assert_equal sign("Zoë"), sign("Zoë".encode(Encoding::ISO_8859_1))
    assert_equal SIGNATURE_42, sign((+"42").force_encoding(Encoding::BINARY))
    assert_equal SIGNATURE_42, sign((+"42").force_encoding(Encoding::US_ASCII))
  end

  def test_refuses_text_that_does_not_convert_to_utf8
    assert_refused ArgumentError, UTF8_MESSAGE, "Zoë".b
    assert_refused ArgumentError, UTF8_MESSAGE, (+"Zo\xEB").force_encoding(Encoding::US_ASCII)
  end

  # Types

  def test_accepts_safe_integers
    assert_equal sign("0"), sign(0)
    assert_equal sign("-7"), sign(-7)
    assert_equal sign("9007199254740991"), sign((2**53) - 1)
    assert_equal sign("-9007199254740991"), sign(-((2**53) - 1))
  end

  def test_refuses_integers_beyond_the_safe_range
    [2**53, -(2**53), 2**64, -(2**64)].each do |user_id|
      assert_refused ArgumentError, INTEGER_MESSAGE, user_id
    end
  end

  def test_refuses_values_that_are_not_a_string_or_an_integer
    [nil, true, false, 42.0, 1.5, Float::NAN, Float::INFINITY, 42r, :"42", ["42"], {}, Object.new]
      .each do |user_id|
        assert_refused TypeError, TYPE_MESSAGE, user_id
      end
  end

  def test_accepts_a_subclass_of_string
    assert_equal SIGNATURE_42, sign(Class.new(String).new("42"))
  end

  # The secret key

  def test_defaults_to_the_environment_variable
    ENV[VARIABLE] = KEY
    assert_equal SIGNATURE_42, Ottertrail.sign_user_id("42")
    assert_equal SIGNATURE_42, Ottertrail.sign_user_id("42", nil)
  end

  def test_an_argument_wins_over_the_environment
    ENV[VARIABLE] = "sk_#{"f" * 64}"
    assert_equal SIGNATURE_42, sign("42", KEY)
  end

  def test_says_when_there_is_no_key
    assert_refused ArgumentError, NO_KEY_MESSAGE, "42", nil
    ENV[VARIABLE] = ""
    assert_refused ArgumentError, NO_KEY_MESSAGE, "42", nil
    ENV[VARIABLE] = KEY
    assert_refused ArgumentError, NO_KEY_MESSAGE, "42", ""
  end

  INVALID_KEYS = [
    KEY.delete_prefix("sk_"),
    "SK_#{KEY.delete_prefix("sk_")}",
    "sk_#{KEY.delete_prefix("sk_").upcase}",
    "#{KEY}0",
    KEY.chop,
    "pk_#{KEY.delete_prefix("sk_")}",
    " #{KEY}",
    "#{KEY}\n",
    "#{KEY}\nsk_#{"0" * 64}",
    "sk_not-a-secret-key",
    "sk_#{"\xFF" * 64}".force_encoding(Encoding::UTF_8),
    KEY.encode(Encoding::UTF_16LE)
  ].freeze

  def test_refuses_an_invalid_key_and_never_shows_it
    INVALID_KEYS.each do |key|
      error = assert_refused(ArgumentError, INVALID_KEY_MESSAGE, "42", key)
      refute_shows_key error, key
    end
  end

  def test_does_not_show_an_invalid_key_from_the_environment
    key = "sk_#{"g" * 64}"
    ENV[VARIABLE] = key
    error = assert_refused(ArgumentError, INVALID_KEY_MESSAGE, "42", nil)
    refute_shows_key error, key
  end

  def test_does_not_show_a_valid_key_when_the_id_is_refused
    error = assert_refused(ArgumentError, LENGTH_MESSAGE, "", KEY)
    refute_shows_key error, KEY
  end

  def test_refuses_a_key_that_is_not_a_string
    [42, :key, true, [KEY]].each do |key|
      error = assert_refused(TypeError, "Ottertrail: the secret key must be a string.", "42", key)
      refute_shows_key error, KEY
    end
  end

  def test_an_invalid_user_id_is_reported_before_the_key
    assert_refused ArgumentError, /user ID/, "", "x"
    assert_refused TypeError, /user ID/, true, "x"
    assert_refused ArgumentError, /user ID/, "", nil
  end
end
