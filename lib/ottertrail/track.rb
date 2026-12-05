# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "securerandom"
require "uri"

module Ottertrail
  # Raised by Ottertrail.track when the instance refused the events, or when they could not be
  # sent after every try. The message never contains the secret key.
  class Error < StandardError
    # @return [Integer, nil] The HTTP status of the instance's answer, or nil when no answer came.
    attr_reader :status
    # @return [String, nil] The instance's error code, such as "unknown_key" or "bad_event".
    attr_reader :code

    def initialize(message, status: nil, code: nil)
      super(message)
      @status = status
      @code = code
    end
  end

  # What the instance did with the events that Ottertrail.track sent.
  #
  # - +stored+: the events stored, a retry's events included.
  # - +too_old+: the events more than 24 hours old, which are not stored.
  # - +ignored+: the events that the instance's plan does not store, as above its limit.
  Result = Data.define(:stored, :too_old, :ignored)

  HOST_VARIABLE = "OTTERTRAIL_HOST"
  EVENTS_PATH = "/api/server-events"
  MAX_EVENTS = 50
  MAX_EVENT_NAME = 200
  MAX_PATH = 2_048
  MAX_PROPERTIES = 30
  MAX_PROPERTY_NAME = 100
  MAX_PROPERTY_TEXT = 500
  MAX_PROPERTIES_BYTES = 8_192
  # The latest time that JavaScript's Date holds, which the instance takes.
  MAX_MOMENT = 8_640_000_000_000_000
  # The tracker's, which mean a page and a visit, and one that a later version may give a meaning.
  RESERVED_NAMES = %w[
    pageview engagement experiment error outbound_link file_download not_found vitals
  ].freeze
  EVENT_KEYS = %i[name user_id properties path occurred_at id].freeze
  UUID = /\A\h{8}(?:-\h{4}){3}-\h{12}\z/
  ENVIRONMENT = /\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\z/
  # The rule of the tracker's data-release. Its \s is JavaScript's: the controls among them, and
  # Zs, U+2028, U+2029, and U+FEFF.
  RELEASE = /\A[^\p{Cc}\p{Cs}\p{Zs}\u2028\u2029\uFEFF]{1,200}\z/
  LOCAL_HOSTS = %w[localhost 127.0.0.1 [::1]].freeze
  DEFAULT_TIMEOUT = 10
  MAX_ATTEMPTS = 3
  # The waits before the second and the third try, when the instance does not say.
  RETRY_WAITS = [1, 2].freeze
  MAX_RETRY_AFTER = 30
  RETRY_STATUSES = [429, 503].freeze
  # A broken answer counts too: a proxy or a dropped connection can cut it.
  NETWORK_ERRORS = [
    IOError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError,
    Net::HTTPBadResponse, Net::ProtocolError
  ].freeze
  private_constant :HOST_VARIABLE, :EVENTS_PATH, :MAX_EVENTS, :MAX_EVENT_NAME, :MAX_PATH,
    :MAX_PROPERTIES, :MAX_PROPERTY_NAME, :MAX_PROPERTY_TEXT, :MAX_PROPERTIES_BYTES, :MAX_MOMENT,
    :RESERVED_NAMES, :EVENT_KEYS, :UUID, :ENVIRONMENT, :RELEASE, :LOCAL_HOSTS, :DEFAULT_TIMEOUT,
    :MAX_ATTEMPTS, :RETRY_WAITS, :MAX_RETRY_AFTER, :RETRY_STATUSES, :NETWORK_ERRORS

  class << self
    # Sends events of signed-in users from your server, and waits for the instance's answer.
    #
    # @param events [Hash, Array<Hash>] One event, or an Array of 1 to 50. Each is a Hash with the
    #   keys +:name+ and +:user_id+, and optionally +:properties+, +:path+, +:occurred_at+, and +:id+.
    # @param host [String, nil] The instance's address, such as https://name.ottertrail.app.
    #   Defaults to +ENV["OTTERTRAIL_HOST"]+.
    # @param secret_key [String, nil] The project's secret key. Defaults to
    #   +ENV["OTTERTRAIL_SECRET_KEY"]+.
    # @param environment [String, nil] Such as "staging". Nil means production.
    # @param release [String, nil] The release of your server, such as "api@2.3.0".
    # @param timeout [Numeric] The seconds that each try waits for the instance.
    # @return [Result] How many events were stored, too old, and ignored.
    # @raise [TypeError] If an argument has the wrong type.
    # @raise [ArgumentError] If an argument is not valid. Nothing is sent then.
    # @raise [Ottertrail::Error] If the instance refused the events, or every try failed.
    def track(events, host: nil, secret_key: nil, environment: nil, release: nil,
      timeout: DEFAULT_TIMEOUT)
      batch = {v: 1} # : Hash[Symbol, untyped]
      batch[:environment] = clean_environment(environment) unless environment.nil?
      batch[:release] = clean_release(release) unless release.nil?
      batch[:events] = clean_events(events)
      seconds = clean_timeout(timeout)
      uri = clean_host(host.nil? ? ENV[HOST_VARIABLE] : host)
      key = clean_secret_key(secret_key.nil? ? ENV[SECRET_KEY_VARIABLE] : secret_key, "track")
      # One body for every try, so that the instance stores each event once, by its ID.
      send_events(uri, key, JSON.generate(batch), seconds)
    end

    private

    def clean_events(events)
      list = case events
      when Hash then [events]
      when Array then events
      else
        raise TypeError, "Ottertrail: the events must be a Hash, or an Array of Hashes."
      end
      if list.empty? || list.length > MAX_EVENTS
        raise ArgumentError, "Ottertrail: send 1 to #{MAX_EVENTS} events at a time."
      end
      now = epoch_ms(Time.now)
      list.map { |event| clean_event(event, now) }
    end

    def clean_event(event, now)
      raise TypeError, "Ottertrail: each event must be a Hash." unless event.is_a?(Hash)
      check_event_keys(event)
      raise ArgumentError, "Ottertrail: every event needs a :name." if event[:name].nil?
      raise ArgumentError, "Ottertrail: every event needs a :user_id." if event[:user_id].nil?

      cleaned = {
        id: clean_id(event[:id]),
        name: clean_name(event[:name]),
        occurredAt: clean_occurred_at(event[:occurred_at], now),
        userId: clean_user_id(event[:user_id])
      } # : Hash[Symbol, untyped]
      cleaned[:path] = clean_path(event[:path]) unless event[:path].nil?
      cleaned[:properties] = clean_properties(event[:properties]) unless event[:properties].nil?
      cleaned
    end

    def check_event_keys(event)
      unknown = event.keys.find { |key| !EVENT_KEYS.include?(key) }
      return if unknown.nil?

      keys = "Its keys are :name, :user_id, :properties, :path, :occurred_at, and :id."
      if unknown.is_a?(String) && EVENT_KEYS.include?(unknown.to_sym)
        raise ArgumentError, "Ottertrail: an event's keys must be Symbols, such as :user_id. #{keys}"
      end
      if unknown.is_a?(Symbol)
        raise ArgumentError, "Ottertrail: an event has an unknown key, #{unknown.inspect}. #{keys}"
      end
      raise ArgumentError, "Ottertrail: an event has an unknown key. #{keys}"
    end

    def clean_id(id)
      return SecureRandom.uuid if id.nil?
      raise TypeError, "Ottertrail: an event's id must be a string." unless id.is_a?(String)
      return id.encode(Encoding::UTF_8) if id.ascii_only? && UUID.match?(id)

      raise ArgumentError,
        "Ottertrail: an event's id must be a UUID, such as 1b4e28ba-2fa1-41d2-883f-0016d3cca427."
    end

    def clean_name(name)
      raise TypeError, "Ottertrail: an event's name must be a string." unless name.is_a?(String)
      text = utf8(name, "an event's name")
      if text.empty? || text.length > MAX_EVENT_NAME
        raise ArgumentError, "Ottertrail: an event's name must be 1 to #{MAX_EVENT_NAME} characters."
      end
      if CONTROL_OR_SURROGATE.match?(text)
        raise ArgumentError, "Ottertrail: an event's name must not contain control characters."
      end
      if RESERVED_NAMES.include?(text)
        raise ArgumentError,
          "Ottertrail: an event from your server cannot have the tracker's name #{text}. " \
          "The tracker's names are: #{RESERVED_NAMES.join(", ")}."
      end
      text
    end

    def clean_occurred_at(occurred_at, now)
      ms = case occurred_at
      when nil then now
      when Time then epoch_ms(occurred_at)
      when Integer then occurred_at
      else
        raise TypeError,
          "Ottertrail: an event's occurred_at must be a Time, or an Integer of milliseconds since 1970."
      end
      return ms if ms.between?(0, MAX_MOMENT)

      raise ArgumentError,
        "Ottertrail: an event's occurred_at must be from 1970 to the year 275760, " \
        "or 0 to #{MAX_MOMENT} milliseconds."
    end

    def epoch_ms(time)
      (time.to_r * 1000).floor
    end

    def clean_path(path)
      raise TypeError, "Ottertrail: an event's path must be a string." unless path.is_a?(String)
      text = utf8(path, "an event's path")
      return text if text.start_with?("/") && !text.start_with?("//") && text.length <= MAX_PATH

      raise ArgumentError,
        "Ottertrail: an event's path must start with one /, such as /checkout, " \
        "and have at most #{MAX_PATH} characters."
    end

    def clean_properties(properties)
      unless properties.is_a?(Hash)
        raise TypeError, "Ottertrail: an event's properties must be a Hash."
      end
      if properties.length > MAX_PROPERTIES
        raise ArgumentError, "Ottertrail: an event can have at most #{MAX_PROPERTIES} properties."
      end
      cleaned = {} # : Hash[String, untyped]
      properties.each do |name, value|
        key = clean_property_name(name)
        if cleaned.key?(key)
          raise ArgumentError, "Ottertrail: two of an event's properties have the same name."
        end
        cleaned[key] = clean_property_value(value)
      end
      if JSON.generate(cleaned).bytesize > MAX_PROPERTIES_BYTES
        raise ArgumentError, "Ottertrail: an event's properties must be at most 8 KB as JSON."
      end
      cleaned
    end

    def clean_property_name(name)
      unless name.is_a?(String) || name.is_a?(Symbol)
        raise TypeError, "Ottertrail: a property's name must be a String or a Symbol."
      end
      text = utf8(name.to_s, "a property's name")
      if text.empty? || utf16_length(text, MAX_PROPERTY_NAME) > MAX_PROPERTY_NAME
        raise ArgumentError,
          "Ottertrail: a property's name must be 1 to #{MAX_PROPERTY_NAME} characters."
      end
      if text.include?("\0")
        raise ArgumentError, "Ottertrail: a property's name must not contain a NUL character."
      end
      text
    end

    def clean_property_value(value)
      case value
      when nil, true, false then value
      when String then clean_property_text(value)
      when Integer
        return value if value.between?(-MAX_SAFE_INTEGER, MAX_SAFE_INTEGER)

        raise ArgumentError,
          "Ottertrail: a property that is an integer must be a safe integer, " \
          "from -(2**53 - 1) to 2**53 - 1."
      when Float
        return value if value.finite?

        raise ArgumentError, "Ottertrail: a property that is a number must be finite."
      else
        raise TypeError,
          "Ottertrail: a property's value must be a String, an Integer, a Float, true, false, or nil."
      end
    end

    def clean_property_text(value)
      text = utf8(value, "a property's value")
      if utf16_length(text, MAX_PROPERTY_TEXT) > MAX_PROPERTY_TEXT
        raise ArgumentError,
          "Ottertrail: a property's value must be at most #{MAX_PROPERTY_TEXT} characters."
      end
      if text.include?("\0")
        raise ArgumentError, "Ottertrail: a property's value must not contain a NUL character."
      end
      text
    end

    def clean_environment(environment)
      raise TypeError, "Ottertrail: the environment must be a string." unless environment.is_a?(String)
      text = utf8(environment, "the environment")
      return text if ENVIRONMENT.match?(text)

      raise ArgumentError,
        "Ottertrail: the environment must be 1 to 64 letters, digits, dots, underscores, or " \
        "hyphens, and start with a letter or a digit, such as staging."
    end

    def clean_release(release)
      raise TypeError, "Ottertrail: the release must be a string." unless release.is_a?(String)
      text = utf8(release, "the release")
      return text if RELEASE.match?(text)

      raise ArgumentError,
        "Ottertrail: the release must be 1 to 200 characters, without spaces or control characters."
    end

    def clean_timeout(timeout)
      seconds = case timeout
      when Integer, Float, Rational then timeout.to_f
      else raise TypeError, "Ottertrail: the timeout must be a number of seconds."
      end
      return seconds if seconds.positive? && seconds.finite?

      raise ArgumentError, "Ottertrail: the timeout must be a number of seconds above 0."
    end

    def clean_host(host)
      if host.nil? || host == ""
        raise ArgumentError,
          "Ottertrail: no instance address. Pass host:, or set #{HOST_VARIABLE}, to the address " \
          "where the instance's dashboard opens, such as https://name.ottertrail.app."
      end
      raise TypeError, "Ottertrail: the host must be a string." unless host.is_a?(String)

      uri = parse_host(host)
      problem = uri.nil? ? "is not a URL" : host_problem(host, uri)
      return uri if uri.is_a?(URI::HTTP) && problem.nil?

      raise ArgumentError,
        "Ottertrail: the host #{problem}. Use the address where the " \
        "instance's dashboard opens, such as https://name.ottertrail.app."
    end

    def parse_host(host)
      host.ascii_only? ? URI.parse(host) : nil
    rescue URI::InvalidURIError
      nil
    end

    def host_problem(text, uri)
      scheme = "must start with https:// (http:// only for localhost)"
      return scheme unless uri.is_a?(URI::HTTP)

      name = uri.host.to_s.downcase
      return "is not a URL" if name.empty?
      return scheme unless uri.scheme == "https" || LOCAL_HOSTS.include?(name)
      return "must not have a user name or a password" unless uri.userinfo.nil?
      if !["", "/"].include?(uri.path) || text.include?("?") || text.include?("#")
        return "must have no path, query, or fragment"
      end
      nil
    end

    def send_events(uri, key, body, timeout)
      attempt = 1
      loop do
        response = begin
          post(uri, key, body, timeout)
        rescue *NETWORK_ERRORS => error
          raise Error, "Ottertrail: the events could not be sent: #{error.message}" if attempt == MAX_ATTEMPTS

          pause(RETRY_WAITS.fetch(attempt - 1))
          attempt += 1
          next
        end
        status = response.code.to_i
        return read_result(response, status) if status == 202
        raise error_of(response, status) unless RETRY_STATUSES.include?(status) && attempt < MAX_ATTEMPTS

        pause(retry_after(response["retry-after"]) || RETRY_WAITS.fetch(attempt - 1))
        attempt += 1
      end
    end

    def post(uri, key, body, timeout)
      http = Net::HTTP.new(uri.hostname.to_s, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = timeout
      http.read_timeout = timeout
      http.write_timeout = timeout
      http.ssl_timeout = timeout
      # The tries are counted here, with the waits that the instance asks for.
      http.max_retries = 0
      request = Net::HTTP::Post.new(EVENTS_PATH)
      request["Authorization"] = "Bearer #{key}"
      request["Content-Type"] = "application/json"
      request["Accept"] = "application/json"
      request["User-Agent"] = "ottertrail-ruby/#{VERSION}"
      request.body = body
      http.start { |connection| connection.request(request) }
    end

    # Seconds as digits, at most MAX_RETRY_AFTER. Nil for anything else, such as a date.
    def retry_after(value)
      text = value.to_s.strip
      return nil unless /\A\d{1,9}\z/.match?(text)

      [text.to_i, MAX_RETRY_AFTER].min
    end

    def pause(seconds)
      sleep(seconds) if seconds.positive?
    end

    def read_result(response, status)
      answer = parse_answer(response)
      counts = answer&.values_at("stored", "tooOld", "ignored")
      if counts.nil? || !counts.all? { |count| count.is_a?(Integer) && count >= 0 }
        raise Error.new("Ottertrail: the instance's answer could not be read.", status:)
      end
      stored, too_old, ignored = counts
      Result.new(stored:, too_old:, ignored:)
    end

    def error_of(response, status)
      answer = parse_answer(response)
      code = answer && answer["error"]
      code = nil unless code.is_a?(String)
      message = answer && answer["message"]
      text = "Ottertrail: the instance answered #{status}"
      text += " #{code}" if code
      text += message.is_a?(String) ? ": #{message}" : "."
      Error.new(text, status:, code:)
    end

    def parse_answer(response)
      return nil unless response["content-type"].to_s.downcase.start_with?("application/json")

      answer = JSON.parse(response.body.to_s)
      answer.is_a?(Hash) ? answer : nil
    rescue JSON::ParserError
      nil
    end
  end
end
