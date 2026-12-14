# frozen_string_literal: true

require "test_helper"
require "test_server"
require "pp"

class ClientTest < Minitest::Test
  KEY = "otk_#{"0123456789abcdef" * 4}"
  PROJECT = "1b4e28ba-2fa1-41d2-883f-0016d3cca427"
  VARIABLES = %w[OTTERTRAIL_API_KEY OTTERTRAIL_HOST].freeze
  OK = TestServer.json(200, {projects: []})

  def setup
    @saved = ENV.to_h.slice(*VARIABLES)
    VARIABLES.each { |name| ENV.delete(name) }
    @pauses = []
    @servers = []
  end

  def teardown
    @servers.each(&:close)
    VARIABLES.each { |name| ENV[name] = @saved[name] }
  end

  def serve(*answers)
    TestServer.new(*answers).tap { |server| @servers << server }
  end

  # A client whose waits between tries are recorded, not slept.
  def client(server, **options)
    pauses = @pauses
    Ottertrail::Client.new(host: server.host, api_key: KEY, **options).tap do |client|
      client.define_singleton_method(:pause) { |seconds| pauses << seconds }
    end
  end

  def refute_shows_key(*texts)
    texts.each do |text|
      refute_includes text.b, KEY.b
      refute_includes text.b, KEY.b[4, 16]
    end
  end

  def error_texts(error)
    [error.message, error.inspect, error.full_message(highlight: false), *error.backtrace]
  end

  # The request

  def test_sends_the_key_only_in_the_authorization_header
    server = serve(OK)
    assert_equal({"projects" => []}, client(server).list_projects)
    request = server.requests.fetch(0)
    assert_equal "GET", request.method
    assert_equal "/api/v1/projects", request.target
    assert_equal "Bearer #{KEY}", request.headers["authorization"]
    assert_equal "application/json", request.headers["accept"]
    assert_equal "ottertrail-ruby/#{Ottertrail::VERSION}", request.headers["user-agent"]
    assert_nil request.headers["content-type"]
    assert_equal "", request.body
    assert_equal 1, request.raw.scan(KEY).length
  end

  def test_sends_the_query_with_lists_repeated
    server = serve(OK)
    client(server).web_analytics(
      PROJECT,
      :period => "custom", "from" => "2026-12-01", :to => "2026-12-14", :country => ["MY", "SG"],
      :"page.contains" => "/products & more", :goal => nil, :page => 2, :pagesOnly => true
    )
    assert_equal(
      "/api/v1/projects/#{PROJECT}/report?period=custom&from=2026-12-01&to=2026-12-14" \
      "&country=MY&country=SG&page.contains=%2Fproducts+%26+more&page=2&pagesOnly=true",
      server.requests.fetch(0).target
    )
  end

  def test_an_empty_query_sends_the_path_alone
    server = serve(OK)
    client(server).web_analytics(PROJECT)
    client(server).web_analytics(PROJECT, {})
    client(server).web_analytics(PROJECT, goal: nil, country: [])
    assert_equal ["/api/v1/projects/#{PROJECT}/report"] * 3, server.requests.map(&:target)
  end

  def test_sends_a_body_as_json
    server = serve(TestServer.json(201, {id: PROJECT, publicKey: "pk_x"}))
    answer = client(server).create_project(name: "Shop", timezone: "Asia/Kuala_Lumpur", sites: ["shop.example"])
    assert_equal({"id" => PROJECT, "publicKey" => "pk_x"}, answer)
    request = server.requests.fetch(0)
    assert_equal "POST", request.method
    assert_equal "/api/v1/projects", request.target
    assert_equal "application/json", request.headers["content-type"]
    assert_equal({"name" => "Shop", "timezone" => "Asia/Kuala_Lumpur", "sites" => ["shop.example"]},
      JSON.parse(request.body))
  end

  def test_sends_put_and_patch
    server = serve(TestServer.json(200, {ok: true}))
    client = client(server)
    client.rename_project(PROJECT, {"name" => "Shop"})
    client.update_goal(PROJECT, "g1", {name: "Paid"})
    assert_equal %w[PATCH PUT], server.requests.map(&:method)
    assert_equal "/api/v1/projects/#{PROJECT}/goals/g1", server.requests[1].target
    assert_equal({"name" => "Paid"}, JSON.parse(server.requests[1].body))
  end

  def test_encodes_each_path_parameter_as_one_segment
    server = serve(OK)
    client = client(server)
    client.service(PROJECT, "api/v1 é?#")
    client.trace(PROJECT, "..")
    client.trace(PROJECT, 42)
    assert_equal(
      [
        "/api/v1/projects/#{PROJECT}/services/api%2Fv1%20%C3%A9%3F%23",
        "/api/v1/projects/#{PROJECT}/traces/%2E%2E",
        "/api/v1/projects/#{PROJECT}/traces/42"
      ],
      server.requests.map(&:target)
    )
  end

  def test_ignores_fields_that_it_does_not_know
    answer = {projects: [{id: PROJECT, name: "Shop", addedLater: {deep: [1, 2]}}], alsoNew: "x"}
    server = serve(TestServer.json(200, answer))
    projects = client(server).list_projects
    assert_equal "Shop", projects["projects"][0]["name"]
    assert_equal({"deep" => [1, 2]}, projects["projects"][0]["addedLater"])
  end

  # Checks before any request

  def test_refuses_bad_parameters_before_any_request
    server = serve(OK)
    client = client(server)
    assert_raises(TypeError) { client.web_analytics(PROJECT, "period=7d") }
    assert_raises(TypeError) { client.web_analytics(PROJECT, period: {a: 1}) }
    assert_raises(TypeError) { client.web_analytics(PROJECT, period: [["7d"]]) }
    assert_raises(TypeError) { client.web_analytics(PROJECT, 1 => "x") }
    assert_raises(ArgumentError) { client.web_analytics(PROJECT, minMs: Float::NAN) }
    assert_raises(TypeError) { client.create_project([]) }
    assert_raises(ArgumentError) { client.create_project(name: Float::INFINITY) }
    assert_raises(TypeError) { client.trace(PROJECT, nil) }
    assert_raises(ArgumentError) { client.trace(PROJECT, "") }
    assert_raises(ArgumentError) { client.trace(PROJECT, "\xFF".b) }
    assert_empty server.requests
  end

  # The host, the key, and the timeout

  def test_reads_the_host_and_the_key_from_the_environment
    server = serve(OK)
    ENV["OTTERTRAIL_HOST"] = server.host
    ENV["OTTERTRAIL_API_KEY"] = KEY
    Ottertrail::Client.new.list_projects
    assert_equal "Bearer #{KEY}", server.requests.fetch(0).headers["authorization"]
  end

  def test_arguments_win_over_the_environment
    server = serve(OK)
    ENV["OTTERTRAIL_HOST"] = "https://elsewhere.invalid"
    ENV["OTTERTRAIL_API_KEY"] = "otk_#{"f" * 64}"
    client(server).list_projects
    assert_equal "Bearer #{KEY}", server.requests.fetch(0).headers["authorization"]
  end

  def test_needs_a_key_of_the_right_form_and_never_shows_it
    host = "https://name.ottertrail.app"
    error = assert_raises(ArgumentError) { Ottertrail::Client.new(host:) }
    assert_equal "Ottertrail: no API key. Pass api_key:, or set OTTERTRAIL_API_KEY. " \
      "Create a key on API keys, in the account's menu.", error.message
    assert_raises(TypeError) { Ottertrail::Client.new(host:, api_key: 42) }
    bad_keys = [
      "sk_#{"0123456789abcdef" * 4}", KEY.upcase.sub("OTK", "otk"), "#{KEY}\n", " #{KEY}",
      KEY[0, 67], "#{KEY}0", "otk_#{"é" * 64}", "#{KEY[0, 60]}\xFF".b
    ]
    bad_keys.each do |key|
      error = assert_raises(ArgumentError) { Ottertrail::Client.new(host:, api_key: key) }
      assert_equal "Ottertrail: the API key is not valid. Use an API key: otk_ followed by 64 " \
        "lower-case hex characters.", error.message
      refute_shows_key(*error_texts(error))
    end
  end

  def test_checks_the_host_as_track_does
    ["http://name.ottertrail.app", "https://name.ottertrail.app/api", "name.ottertrail.app"].each do |host|
      assert_raises(ArgumentError) { Ottertrail::Client.new(host:, api_key: KEY) }
    end
    error = assert_raises(ArgumentError) { Ottertrail::Client.new(api_key: KEY) }
    assert_match(/\AOttertrail: no instance address\. Pass host:, or set OTTERTRAIL_HOST/, error.message)
  end

  def test_checks_the_timeout
    assert_raises(TypeError) { Ottertrail::Client.new(host: "https://a.example", api_key: KEY, timeout: "5") }
    assert_raises(ArgumentError) { Ottertrail::Client.new(host: "https://a.example", api_key: KEY, timeout: 0) }
  end

  def test_inspect_shows_the_host_and_never_the_key
    client = Ottertrail::Client.new(host: "https://name.ottertrail.app/", api_key: KEY)
    assert_equal '#<Ottertrail::Client host="https://name.ottertrail.app" timeout=10.0>', client.inspect
    refute_shows_key client.inspect, client.to_s, client.pretty_inspect, PP.pp(client, +"")
  end

  # Errors

  def test_a_refusal_is_an_api_error
    server = serve(TestServer.json(404, {error: "not_found", message: "The project was not found."}))
    error = assert_raises(Ottertrail::APIError) { client(server).web_analytics(PROJECT) }
    assert_kind_of Ottertrail::Error, error
    assert_equal 404, error.status
    assert_equal "not_found", error.code
    assert_equal "The project was not found.", error.api_message
    assert_equal "Ottertrail: the instance answered 404 not_found: The project was not found.", error.message
    refute_shows_key(*error_texts(error))
  end

  def test_other_refusals_are_not_retried
    {400 => "bad_request", 401 => "invalid_key", 403 => "read_only", 409 => "too_many_keys", 500 => "internal"}
      .each do |status, code|
        server = serve(TestServer.json(status, {error: code, message: "Something is wrong."}))
        error = assert_raises(Ottertrail::APIError) { client(server).list_projects }
        assert_equal 1, server.requests.length
        assert_equal [status, code], [error.status, error.code]
      end
    assert_empty @pauses
  end

  def test_an_answer_that_is_not_json
    server = serve([500, {"Content-Type" => "text/html"}, "<h1>Error #{KEY}</h1>"])
    error = assert_raises(Ottertrail::APIError) { client(server).list_projects }
    assert_equal 500, error.status
    assert_nil error.code
    assert_nil error.api_message
    assert_equal "Ottertrail: the instance answered 500.", error.message
    refute_shows_key(*error_texts(error))
  end

  def test_a_success_that_cannot_be_read
    [
      [200, {"Content-Type" => "text/plain"}, "ok"],
      [200, {"Content-Type" => "application/json"}, "{"],
      TestServer.json(200, [1, 2])
    ].each do |answer|
      error = assert_raises(Ottertrail::APIError) { client(serve(answer)).list_projects }
      assert_equal 200, error.status
      assert_equal "Ottertrail: the instance's answer could not be read.", error.message
    end
  end

  def test_a_redirect_is_not_followed
    server = serve([307, {"Location" => "https://analytics.example.com:8443/api/v1/projects?x=1"}, ""])
    error = assert_raises(Ottertrail::APIError) { client(server).list_projects }
    assert_equal 1, server.requests.length
    assert_equal 307, error.status
    assert_equal "Ottertrail: the instance answered 307. The instance is at " \
      "https://analytics.example.com:8443 now. Use that address as the host.", error.message
  end

  def test_a_network_error
    closed = TCPServer.new("127.0.0.1", 0)
    port = closed.addr[1]
    closed.close
    client = Ottertrail::Client.new(host: "http://127.0.0.1:#{port}", api_key: KEY)
    pauses = @pauses
    client.define_singleton_method(:pause) { |seconds| pauses << seconds }
    error = assert_raises(Ottertrail::NetworkError) { client.list_projects }
    refute_kind_of Ottertrail::TimeoutError, error
    assert_kind_of Ottertrail::Error, error
    assert_equal [1, 2], @pauses
    assert_nil error.status
    assert_nil error.code
    assert_match(/\AOttertrail: the request could not be sent: /, error.message)
    refute_shows_key(*error_texts(error))
  end

  # Retries

  def test_retries_a_get_after_429_502_503_and_504
    [429, 502, 503, 504].each do |status|
      @pauses.clear
      server = serve(TestServer.json(status, {error: "busy"}), OK)
      assert_equal({"projects" => []}, client(server).list_projects)
      assert_equal 2, server.requests.length
      assert_equal [1], @pauses
    end
  end

  def test_gives_up_after_3_tries_waiting_1_then_2_seconds
    server = serve(TestServer.json(503, {error: "unavailable", message: "The database does not answer."}))
    error = assert_raises(Ottertrail::APIError) { client(server).list_projects }
    assert_equal 3, server.requests.length
    assert_equal [1, 2], @pauses
    assert_equal 503, error.status
    assert_equal "unavailable", error.code
  end

  def test_waits_as_retry_after_says_at_most_30_seconds
    server = serve(
      TestServer.json(429, {error: "too_many_requests"}, "Retry-After" => "7"),
      TestServer.json(429, {error: "too_many_requests"}, "Retry-After" => "3600"),
      OK
    )
    client(server).list_projects
    assert_equal [7, 30], @pauses
  end

  def test_a_retry_after_that_is_not_seconds_waits_the_default
    server = serve(TestServer.json(429, {error: "too_many_requests"}, "Retry-After" => "Wed, 21 Oct 2026 07:28:00 GMT"), OK)
    client(server).list_projects
    assert_equal [1], @pauses
  end

  def test_retries_put_and_patch_with_the_same_body
    server = serve(TestServer.json(503, {error: "unavailable"}), :close, TestServer.json(200, {}))
    client(server).rename_project(PROJECT, name: "Shop")
    assert_equal ["PATCH"] * 3, server.requests.map(&:method)
    assert_equal [server.requests[0].body] * 3, server.requests.map(&:body)

    server = serve(TestServer.json(504, {}), TestServer.json(200, {}))
    client(server).assign_error(PROJECT, "f1", memberId: "m1")
    assert_equal ["PUT"] * 2, server.requests.map(&:method)
  end

  def test_retries_a_post_only_after_429
    server = serve(TestServer.json(429, {error: "too_many_requests"}, "Retry-After" => "2"), TestServer.json(201, {id: "g1"}))
    assert_equal({"id" => "g1"}, client(server).create_goal(PROJECT, name: "Paid"))
    assert_equal 2, server.requests.length
    assert_equal [2], @pauses

    [502, 503, 504].each do |status|
      server = serve(TestServer.json(status, {error: "unavailable"}))
      error = assert_raises(Ottertrail::APIError) { client(server).create_goal(PROJECT, name: "Paid") }
      assert_equal 1, server.requests.length
      assert_equal status, error.status
    end
  end

  def test_a_post_is_not_retried_after_a_network_error
    server = serve(:close, TestServer.json(201, {}))
    assert_raises(Ottertrail::NetworkError) { client(server).create_goal(PROJECT, name: "Paid") }
    assert_equal 1, server.requests.length
    assert_empty @pauses
  end

  def test_a_get_is_retried_after_a_connection_closed_without_an_answer
    server = serve(:close, OK)
    assert_equal({"projects" => []}, client(server).list_projects)
    assert_equal 2, server.requests.length
  end

  # The timeout

  def test_each_try_has_its_timeout
    server = serve(:hang)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = assert_raises(Ottertrail::TimeoutError) { client(server, timeout: 0.2).list_projects }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    assert_kind_of Ottertrail::NetworkError, error
    assert_equal 3, server.requests.length
    assert_equal [1, 2], @pauses
    assert_operator elapsed, :<, 3
    assert_equal "Ottertrail: the instance did not answer within 0.2 seconds.", error.message
    refute_shows_key(*error_texts(error))
  end

  def test_a_timeout_then_an_answer
    server = serve(:hang, OK)
    assert_equal({"projects" => []}, client(server, timeout: 0.2).list_projects)
    assert_equal 2, server.requests.length
  end

  def test_a_post_that_times_out_is_not_sent_again
    server = serve(:hang, TestServer.json(201, {}))
    assert_raises(Ottertrail::TimeoutError) { client(server, timeout: 0.2).create_goal(PROJECT, name: "Paid") }
    assert_equal 1, server.requests.length
  end
end
