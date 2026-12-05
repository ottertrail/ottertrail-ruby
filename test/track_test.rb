# frozen_string_literal: true

require "test_helper"
require "test_server"
require "date"

class TrackTest < Minitest::Test
  KEY = "sk_#{"0123456789abcdef" * 4}"
  ID = "1b4e28ba-2fa1-41d2-883f-0016d3cca427"
  UUID_V4 = /\A\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z/
  RESERVED = %w[pageview engagement experiment error outbound_link file_download not_found vitals].freeze
  ORIGINAL_PAUSE = Ottertrail.singleton_class.instance_method(:pause)

  def setup
    @saved = ENV.to_h.slice("OTTERTRAIL_SECRET_KEY", "OTTERTRAIL_HOST")
    ENV.delete("OTTERTRAIL_SECRET_KEY")
    ENV.delete("OTTERTRAIL_HOST")
    @pauses = pauses = []
    # The waits between tries are recorded, not slept.
    replace_pause { |seconds| pauses << seconds }
    @servers = []
  end

  def teardown
    replace_pause(ORIGINAL_PAUSE)
    @servers.each(&:close)
    %w[OTTERTRAIL_SECRET_KEY OTTERTRAIL_HOST].each { |name| ENV[name] = @saved[name] }
  end

  def replace_pause(method = nil, &block)
    Ottertrail.singleton_class.remove_method(:pause)
    Ottertrail.singleton_class.define_method(:pause, method || block)
    Ottertrail.singleton_class.send(:private, :pause)
  end

  def serve(*answers)
    TestServer.new(*answers).tap { |server| @servers << server }
  end

  def event(**fields)
    {name: "subscription_started", user_id: "42"}.merge(fields)
  end

  def track(events, server, **options)
    Ottertrail.track(events, host: server.host, secret_key: KEY, **options)
  end

  def sent(server, index = 0)
    JSON.parse(server.requests.fetch(index).body)
  end

  # Sends events that are refused before any request, and checks the error.
  def assert_refused(error_class, message, events = event, **options)
    server = serve
    error = assert_raises(error_class) do
      Ottertrail.track(events, host: server.host, secret_key: KEY, **options)
    end
    if message.is_a?(Regexp)
      assert_match message, error.message
    else
      assert_equal message, error.message
    end
    assert_empty server.requests
    error
  end

  def refute_shows_key(error, key = KEY)
    texts = [error.message, error.inspect, error.full_message(highlight: false), *error.backtrace]
    texts << error.cause.message if error.cause
    texts.each do |text|
      refute_includes text.b, key.b
      refute_includes text.b, key.b[3, 17]
    end
  end

  # The request

  def test_sends_one_event_and_returns_the_counts
    server = serve(TestServer.stored(1, 0, 0))
    occurred_at = Time.at(1_796_457_690, 86_500, :usec)
    result = track(
      event(id: ID, occurred_at:, path: "/checkout", properties: {plan: "team"}),
      server, environment: "staging", release: "api@2.3.0"
    )

    assert_equal Ottertrail::Result.new(stored: 1, too_old: 0, ignored: 0), result
    request = server.requests.fetch(0)
    assert_equal "POST", request.method
    assert_equal "/api/server-events", request.target
    assert_equal "application/json", request.headers["content-type"]
    assert_equal "Bearer #{KEY}", request.headers["authorization"]
    assert_equal(
      {
        "v" => 1, "environment" => "staging", "release" => "api@2.3.0",
        "events" => [{
          "id" => ID, "name" => "subscription_started", "occurredAt" => 1_796_457_690_086,
          "userId" => "42", "path" => "/checkout", "properties" => {"plan" => "team"}
        }]
      },
      JSON.parse(request.body)
    )
  end

  def test_leaves_out_what_is_not_given
    server = serve
    track(event(id: ID, occurred_at: 1_796_457_690_086), server)
    assert_equal(
      {
        "v" => 1,
        "events" => [{
          "id" => ID, "name" => "subscription_started", "occurredAt" => 1_796_457_690_086,
          "userId" => "42"
        }]
      },
      sent(server)
    )
  end

  def test_returns_every_count
    server = serve(TestServer.stored(2, 1, 3))
    result = track([event, event, event], server)
    assert_equal 2, result.stored
    assert_equal 1, result.too_old
    assert_equal 3, result.ignored
  end

  def test_the_secret_key_is_only_in_the_authorization_header
    server = serve
    track(event(properties: {note: "x"}), server)
    raw = server.requests.fetch(0).raw
    assert_equal 1, raw.scan(KEY).length
    assert_includes raw, "Authorization: Bearer #{KEY}\r\n"
    refute_includes server.requests.fetch(0).body, KEY
  end

  def test_default_id_and_time
    server = serve
    before = (Time.now.to_r * 1000).floor
    track([event, event], server)
    after = (Time.now.to_r * 1000).floor
    events = sent(server)["events"]
    events.each do |sent_event|
      assert_match UUID_V4, sent_event["id"]
      assert_includes before..after, sent_event["occurredAt"]
    end
    refute_equal events[0]["id"], events[1]["id"]
  end

  def test_trims_the_user_id_as_sign_user_id_does
    server = serve
    track([event(user_id: " 　 42\t"), event(user_id: 42), event(user_id: -((2**53) - 1))], server)
    assert_equal ["42", "42", "-9007199254740991"], sent(server)["events"].map { |e| e["userId"] }
  end

  def test_sends_properties_of_every_kind
    server = serve
    properties = {:plan => "team", "seats" => 5, :price => 9.5, :trial => false, :coupon => nil}
    track(event(properties:), server)
    assert_equal(
      {"plan" => "team", "seats" => 5, "price" => 9.5, "trial" => false, "coupon" => nil},
      sent(server)["events"][0]["properties"]
    )
  end

  def test_sends_a_path_as_given
    server = serve
    track(event(path: "/checkout?step=2#top"), server)
    assert_equal "/checkout?step=2#top", sent(server)["events"][0]["path"]
  end

  def test_converts_text_to_utf8
    server = serve
    track(event(name: "Zoë".encode(Encoding::ISO_8859_1), user_id: "Zoë 🦦".encode(Encoding::UTF_16LE)), server)
    sent_event = sent(server)["events"][0]
    assert_equal "Zoë", sent_event["name"]
    assert_equal "Zoë 🦦", sent_event["userId"]
  end

  def test_accepts_50_events
    server = serve(TestServer.stored(50))
    assert_equal 50, track(Array.new(50) { event }, server).stored
    assert_equal 50, sent(server)["events"].length
  end

  def test_an_integer_time_is_milliseconds
    server = serve
    track([event(occurred_at: 0), event(occurred_at: 8_640_000_000_000_000)], server)
    assert_equal [0, 8_640_000_000_000_000], sent(server)["events"].map { |e| e["occurredAt"] }
  end

  def test_does_not_change_the_events_it_is_given
    server = serve
    given = event(user_id: " 42 ", properties: {plan: "team"}).freeze
    track(given, server)
    assert_equal({name: "subscription_started", user_id: " 42 ", properties: {plan: "team"}}, given)
  end

  # The host and the key

  def test_reads_the_host_and_the_key_from_the_environment
    server = serve
    ENV["OTTERTRAIL_HOST"] = server.host
    ENV["OTTERTRAIL_SECRET_KEY"] = KEY
    assert_equal 1, Ottertrail.track(event).stored
    assert_equal "Bearer #{KEY}", server.requests.fetch(0).headers["authorization"]
  end

  def test_arguments_win_over_the_environment
    server = serve
    ENV["OTTERTRAIL_HOST"] = "https://elsewhere.invalid"
    ENV["OTTERTRAIL_SECRET_KEY"] = "sk_#{"f" * 64}"
    track(event, server)
    assert_equal "Bearer #{KEY}", server.requests.fetch(0).headers["authorization"]
  end

  def test_accepts_a_host_with_a_trailing_slash_and_any_case
    server = serve
    Ottertrail.track(event, host: "#{server.host}/", secret_key: KEY)
    Ottertrail.track(event, host: server.host.sub("http://127.0.0.1", "HTTP://127.0.0.1"), secret_key: KEY)
    assert_equal 2, server.requests.length
  end

  def test_accepts_localhost_over_http
    server = serve
    Ottertrail.track(event, host: server.host.sub("127.0.0.1", "localhost"), secret_key: KEY)
    assert_equal 1, server.requests.length
  end

  # Checks of the events

  def test_refuses_events_that_are_not_a_hash_or_an_array
    [nil, "event", 42, :event].each do |events|
      assert_refused TypeError, "Ottertrail: the events must be a Hash, or an Array of Hashes.", events
    end
  end

  def test_refuses_no_events_and_more_than_50
    message = "Ottertrail: send 1 to 50 events at a time."
    assert_refused ArgumentError, message, []
    assert_refused ArgumentError, message, Array.new(51) { event }
  end

  def test_refuses_an_event_that_is_not_a_hash
    assert_refused TypeError, "Ottertrail: each event must be a Hash.", [event, "event"]
  end

  def test_refuses_unknown_keys
    assert_refused ArgumentError, /\AOttertrail: an event has an unknown key, :userId\. Its keys are/,
      {name: "a", userId: "42"}
    assert_refused ArgumentError, /\AOttertrail: an event's keys must be Symbols, such as :user_id\./,
      {"name" => "a", "user_id" => "42"}
    assert_refused ArgumentError, /\AOttertrail: an event has an unknown key\. Its keys are/,
      event.merge(42 => "x")
  end

  def test_needs_a_name_and_a_user_id
    assert_refused ArgumentError, "Ottertrail: every event needs a :name.", {user_id: "42"}
    assert_refused ArgumentError, "Ottertrail: every event needs a :user_id.", {name: "a"}
    assert_refused ArgumentError, "Ottertrail: every event needs a :user_id.", {name: "a", user_id: nil}
  end

  def test_refuses_bad_names
    length = "Ottertrail: an event's name must be 1 to 200 characters."
    assert_refused ArgumentError, length, event(name: "")
    assert_refused ArgumentError, length, event(name: "a" * 201)
    assert_equal 1, track(event(name: "🦦" * 200), serve).stored
    ["a\nb", "a\u0000b", "a\u007Fb", "a\u0085b"].each do |name|
      assert_refused ArgumentError, "Ottertrail: an event's name must not contain control characters.",
        event(name:)
    end
    [:signup, 42, ["signup"]].each do |name|
      assert_refused TypeError, "Ottertrail: an event's name must be a string.", event(name:)
    end
    assert_refused ArgumentError, "Ottertrail: an event's name must be valid UTF-8.",
      event(name: (+"\xFF").force_encoding(Encoding::UTF_8))
  end

  def test_refuses_the_trackers_names
    RESERVED.each do |name|
      assert_refused ArgumentError,
        "Ottertrail: an event from your server cannot have the tracker's name #{name}. " \
        "The tracker's names are: #{RESERVED.join(", ")}.",
        event(name:)
    end
    assert_equal 1, track(event(name: "Pageview"), serve).stored
  end

  def test_refuses_bad_user_ids_with_the_messages_of_sign_user_id
    assert_refused ArgumentError, "Ottertrail: the user ID must be 1 to 200 characters after trimming.",
      event(user_id: "   ")
    assert_refused ArgumentError, "Ottertrail: the user ID must be 1 to 200 characters after trimming.",
      event(user_id: "a" * 201)
    assert_refused ArgumentError,
      "Ottertrail: the user ID must not contain control characters or unpaired surrogates.",
      event(user_id: "a\nb")
    assert_refused TypeError, "Ottertrail: the user ID must be a string or an integer.",
      event(user_id: 42.0)
    assert_refused ArgumentError, /safe integer/, event(user_id: 2**53)
  end

  def test_refuses_bad_properties
    assert_refused TypeError, "Ottertrail: an event's properties must be a Hash.",
      event(properties: [["plan", "team"]])
    assert_refused ArgumentError, "Ottertrail: an event can have at most 30 properties.",
      event(properties: (1..31).to_h { |n| ["p#{n}", n] })
    assert_equal 1, track(event(properties: (1..30).to_h { |n| ["p#{n}", n] }), serve).stored
    assert_refused TypeError, "Ottertrail: a property's name must be a String or a Symbol.",
      event(properties: {1 => "x"})
    name_length = "Ottertrail: a property's name must be 1 to 100 characters."
    assert_refused ArgumentError, name_length, event(properties: {"" => "x"})
    assert_refused ArgumentError, name_length, event(properties: {"a" * 101 => "x"})
    assert_refused ArgumentError, name_length, event(properties: {"🦦" * 51 => "x"})
    assert_refused ArgumentError, "Ottertrail: a property's name must not contain a NUL character.",
      event(properties: {"a\u0000" => "x"})
    assert_refused ArgumentError, "Ottertrail: two of an event's properties have the same name.",
      event(properties: {:plan => "a", "plan" => "b"})
  end

  def test_refuses_bad_property_values
    assert_refused ArgumentError, "Ottertrail: a property's value must be at most 500 characters.",
      event(properties: {plan: "a" * 501})
    assert_refused ArgumentError, "Ottertrail: a property's value must be at most 500 characters.",
      event(properties: {plan: "🦦" * 251})
    assert_equal 1, track(event(properties: {plan: "a" * 500, tabs: "a\tb"}), serve).stored
    assert_refused ArgumentError, "Ottertrail: a property's value must not contain a NUL character.",
      event(properties: {plan: "a\u0000"})
    assert_refused ArgumentError, "Ottertrail: a property's value must be valid UTF-8.",
      event(properties: {plan: "\xFF".b})
    [Float::NAN, Float::INFINITY, -Float::INFINITY].each do |value|
      assert_refused ArgumentError, "Ottertrail: a property that is a number must be finite.",
        event(properties: {price: value})
    end
    assert_refused ArgumentError, /\AOttertrail: a property that is an integer must be a safe integer/,
      event(properties: {seats: 2**53})
    [:team, [1], {a: 1}, 1r, Object.new].each do |value|
      assert_refused TypeError,
        "Ottertrail: a property's value must be a String, an Integer, a Float, true, false, or nil.",
        event(properties: {plan: value})
    end
  end

  def test_refuses_properties_above_8_kb
    big = (1..17).to_h { |n| ["p#{n.to_s.rjust(2, "0")}", "a" * 480] }
    assert_operator JSON.generate(big).bytesize, :>, 8192
    assert_refused ArgumentError, "Ottertrail: an event's properties must be at most 8 KB as JSON.",
      event(properties: big)
    fits = (1..16).to_h { |n| ["p#{n.to_s.rjust(2, "0")}", "a" * 500] }
    assert_operator JSON.generate(fits).bytesize, :<=, 8192
    assert_equal 1, track(event(properties: fits), serve).stored
  end

  def test_refuses_bad_paths
    message = "Ottertrail: an event's path must start with one /, such as /checkout, " \
      "and have at most 2048 characters."
    ["", "checkout", "//evil.example/x", "https://example.com/x", "/#{"a" * 2048}"].each do |path|
      assert_refused ArgumentError, message, event(path:)
    end
    assert_equal 1, track(event(path: "/#{"a" * 2047}"), serve).stored
    assert_refused TypeError, "Ottertrail: an event's path must be a string.", event(path: :checkout)
  end

  def test_refuses_bad_times
    type = "Ottertrail: an event's occurred_at must be a Time, or an Integer of milliseconds since 1970."
    [1.5, "2026-12-05", Date.today].each do |occurred_at|
      assert_refused TypeError, type, event(occurred_at:)
    end
    [-1, 8_640_000_000_000_001, Time.at(-1)].each do |occurred_at|
      assert_refused ArgumentError, /\AOttertrail: an event's occurred_at must be from 1970/,
        event(occurred_at:)
    end
  end

  def test_refuses_bad_ids
    message = "Ottertrail: an event's id must be a UUID, such as 1b4e28ba-2fa1-41d2-883f-0016d3cca427."
    ["", "42", "#{ID}0", ID.delete("-"), "{#{ID}}", "#{ID}\n"].each do |id|
      assert_refused ArgumentError, message, event(id:)
    end
    assert_refused TypeError, "Ottertrail: an event's id must be a string.", event(id: 42)
    assert_equal 1, track(event(id: ID.upcase), serve).stored
  end

  # Checks of the options

  def test_refuses_bad_environments
    message = /\AOttertrail: the environment must be 1 to 64 letters/
    ["", ".staging", "-x", "a" * 65, "pre prod", "préprod", "a/b"].each do |environment|
      assert_refused ArgumentError, message, environment:
    end
    assert_refused TypeError, "Ottertrail: the environment must be a string.", environment: :staging
    server = serve
    track(event, server, environment: "A1._-#{"x" * 58}")
    assert_equal "A1._-#{"x" * 58}", sent(server)["environment"]
  end

  def test_refuses_bad_releases
    message = "Ottertrail: the release must be 1 to 200 characters, without spaces or control characters."
    ["", "a b", "a　b", "a b", "a﻿b", "a\u0000", "a" * 201].each do |release|
      assert_refused ArgumentError, message, release:
    end
    assert_refused TypeError, "Ottertrail: the release must be a string.", release: 2
    assert_equal 1, track(event, serve, release: "🦦" * 200).stored
  end

  def test_refuses_bad_timeouts
    [0, -1, Float::NAN, Float::INFINITY].each do |timeout|
      assert_refused ArgumentError, "Ottertrail: the timeout must be a number of seconds above 0.", timeout:
    end
    ["10", nil, Complex(1, 0)].each do |timeout|
      assert_refused TypeError, "Ottertrail: the timeout must be a number of seconds.", timeout:
    end
  end

  def test_refuses_bad_hosts
    server = serve
    {
      "ftp://example.com" => "must start with https:// (http:// only for localhost)",
      "http://example.com" => "must start with https:// (http:// only for localhost)",
      "http://10.0.0.1:3011" => "must start with https:// (http:// only for localhost)",
      "https://user:pass@example.com" => "must not have a user name or a password",
      "https://example.com/api" => "must have no path, query, or fragment",
      "https://example.com/?a=1" => "must have no path, query, or fragment",
      "https://example.com?" => "must have no path, query, or fragment",
      "https://example.com/#top" => "must have no path, query, or fragment",
      "example.com" => "must start with https:// (http:// only for localhost)",
      "localhost:3011" => "must start with https:// (http:// only for localhost)",
      "https://" => "is not a URL",
      "https://exa mple.com" => "is not a URL",
      "https://exämple.com" => "is not a URL"
    }.each do |host, problem|
      error = assert_raises(ArgumentError, host) { Ottertrail.track(event, host:, secret_key: KEY) }
      assert_equal "Ottertrail: the host #{problem}. Use the address where the instance's " \
        "dashboard opens, such as https://name.ottertrail.app.", error.message
    end
    assert_empty server.requests
  end

  def test_needs_a_host
    message = "Ottertrail: no instance address. Pass host:, or set OTTERTRAIL_HOST, to the address " \
      "where the instance's dashboard opens, such as https://name.ottertrail.app."
    error = assert_raises(ArgumentError) { Ottertrail.track(event, secret_key: KEY) }
    assert_equal message, error.message
    ENV["OTTERTRAIL_HOST"] = ""
    error = assert_raises(ArgumentError) { Ottertrail.track(event, secret_key: KEY) }
    assert_equal message, error.message
    error = assert_raises(TypeError) { Ottertrail.track(event, host: :local, secret_key: KEY) }
    assert_equal "Ottertrail: the host must be a string.", error.message
  end

  def test_refuses_a_missing_or_bad_key_and_never_shows_it
    server = serve
    error = assert_raises(ArgumentError) { Ottertrail.track(event, host: server.host) }
    assert_equal "Ottertrail: no secret key. Pass it to Ottertrail.track, or set OTTERTRAIL_SECRET_KEY.",
      error.message
    ["sk_#{"A" * 64}", "#{KEY}\n", "pk_#{"0" * 64}"].each do |key|
      error = assert_raises(ArgumentError) { Ottertrail.track(event, host: server.host, secret_key: key) }
      assert_match(/\AOttertrail: the secret key is not valid\./, error.message)
      refute_shows_key error, key
    end
    ENV["OTTERTRAIL_SECRET_KEY"] = "sk_#{"g" * 64}"
    error = assert_raises(ArgumentError) { Ottertrail.track(event, host: server.host) }
    refute_shows_key error, "sk_#{"g" * 64}"
    assert_empty server.requests
  end

  # Answers and retries

  def test_retries_429_and_503_with_the_same_body
    server = serve(
      TestServer.json(503, {error: "unavailable", message: "Send them again."}, "Retry-After" => "0"),
      TestServer.json(429, {error: "too_many", message: "Too many events."}, "Retry-After" => "3"),
      TestServer.stored(2)
    )
    result = track([event, event], server)
    assert_equal 2, result.stored
    assert_equal 3, server.requests.length
    assert_equal [0, 3], @pauses
    bodies = server.requests.map(&:body)
    assert_equal [bodies[0]] * 3, bodies
    assert_equal 2, JSON.parse(bodies[0])["events"].map { |e| e["id"] }.uniq.length
  end

  def test_waits_at_most_30_seconds
    server = serve(
      TestServer.json(503, {error: "unavailable"}, "Retry-After" => "3600"),
      TestServer.stored
    )
    track(event, server)
    assert_equal [30], @pauses
  end

  def test_waits_1_then_2_seconds_without_retry_after_and_gives_up_after_3_tries
    answer = TestServer.json(503, {error: "unavailable", message: "The events could not be saved. Send them again."})
    server = serve(answer)
    error = assert_raises(Ottertrail::Error) { track(event, server) }
    assert_equal 3, server.requests.length
    assert_equal [1, 2], @pauses
    assert_equal 503, error.status
    assert_equal "unavailable", error.code
    assert_equal "Ottertrail: the instance answered 503 unavailable: " \
      "The events could not be saved. Send them again.", error.message
  end

  def test_a_retry_after_that_is_not_seconds_waits_the_default
    server = serve(
      TestServer.json(429, {error: "too_many"}, "Retry-After" => "Wed, 21 Oct 2026 07:28:00 GMT"),
      TestServer.json(429, {error: "too_many"}, "Retry-After" => "-5"),
      TestServer.stored
    )
    track(event, server)
    assert_equal [1, 2], @pauses
  end

  def test_other_answers_are_not_retried
    {
      400 => "bad_event", 401 => "unknown_key", 403 => "refused", 413 => "too_large", 415 => "bad_type"
    }.each do |status, code|
      server = serve(TestServer.json(status, {error: code, message: "Something is wrong."}))
      error = assert_raises(Ottertrail::Error) { track(event, server) }
      assert_equal 1, server.requests.length
      assert_equal status, error.status
      assert_equal code, error.code
      assert_equal "Ottertrail: the instance answered #{status} #{code}: Something is wrong.", error.message
      refute_shows_key error
    end
    assert_empty @pauses
  end

  def test_an_answer_that_is_not_json
    server = serve([404, {"Content-Type" => "text/html"}, "<h1>Not found #{KEY}</h1>"])
    error = assert_raises(Ottertrail::Error) { track(event, server) }
    assert_equal 404, error.status
    assert_nil error.code
    assert_equal "Ottertrail: the instance answered 404.", error.message
  end

  def test_a_redirect_is_not_followed
    server = serve([308, {"Location" => "https://elsewhere.invalid/api/server-events"}, ""])
    error = assert_raises(Ottertrail::Error) { track(event, server) }
    assert_equal 308, error.status
    assert_equal 1, server.requests.length
  end

  def test_a_202_that_cannot_be_read
    [
      [202, {"Content-Type" => "text/plain"}, "ok"],
      TestServer.json(202, {stored: 1}),
      TestServer.json(202, {stored: "1", tooOld: 0, ignored: 0}),
      TestServer.json(202, [1, 0, 0])
    ].each do |answer|
      error = assert_raises(Ottertrail::Error) { track(event, serve(answer)) }
      assert_equal 202, error.status
      assert_equal "Ottertrail: the instance's answer could not be read.", error.message
    end
  end

  def test_retries_network_errors
    closed = TCPServer.new("127.0.0.1", 0)
    port = closed.addr[1]
    closed.close
    error = assert_raises(Ottertrail::Error) do
      Ottertrail.track(event, host: "http://127.0.0.1:#{port}", secret_key: KEY)
    end
    assert_equal [1, 2], @pauses
    assert_nil error.status
    assert_nil error.code
    assert_match(/\AOttertrail: the events could not be sent: /, error.message)
    refute_shows_key error
  end

  def test_retries_a_connection_closed_without_an_answer
    server = serve(:close, TestServer.stored)
    assert_equal 1, track(event, server).stored
    assert_equal 2, server.requests.length
    assert_equal [1], @pauses
  end

  def test_each_try_has_its_timeout
    server = serve(:hang)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = assert_raises(Ottertrail::Error) { track(event, server, timeout: 0.2) }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    assert_equal 3, server.requests.length
    assert_equal [1, 2], @pauses
    assert_nil error.status
    assert_operator elapsed, :<, 3
    refute_shows_key error
  end

  def test_a_timeout_then_an_answer
    server = serve(:hang, TestServer.stored)
    assert_equal 1, track(event, server, timeout: 0.2).stored
    assert_equal server.requests[0].body, server.requests[1].body
  end
end
