# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

require_relative "transport"

module Ottertrail
  # Raised by Ottertrail::Client when the instance refused a request, or when its answer could not
  # be read. The message never contains the API key.
  class APIError < Error
    # @return [String, nil] The instance's own text, from the +message+ of its answer.
    attr_reader :api_message

    def initialize(message, status:, code: nil, api_message: nil)
      super(message, status:, code:)
      @api_message = api_message
    end
  end

  # Raised by Ottertrail::Client when a request could not reach the instance, or its answer did
  # not come, after every try. Its status and code are nil.
  class NetworkError < Error
  end

  # A NetworkError for an answer that did not come within the timeout.
  class TimeoutError < NetworkError
  end

  # A client of an instance's API, version 1, with a person's API key.
  #
  # Each operation of the API is a method, named as its operationId, such as +list_projects+. Path
  # parameters come first, in the path's order. A GET takes its query parameters in an optional
  # Hash, and other methods take their JSON body in a Hash. Each method returns the instance's
  # answer as a Hash with String keys.
  #
  #   client = Ottertrail::Client.new
  #   projects = client.list_projects["projects"]
  #   client.web_analytics(projects[0]["id"], period: "30d", country: ["MY", "SG"])
  class Client
    KEY_VARIABLE = "OTTERTRAIL_API_KEY"
    API_KEY = /\Aotk_[0-9a-f]{64}\z/
    REQUESTS = {
      get: Net::HTTP::Get, post: Net::HTTP::Post, put: Net::HTTP::Put, patch: Net::HTTP::Patch
    }.freeze
    RETRY_STATUSES = [429, 502, 503, 504].freeze
    # The instance refuses 429 before it does any work, so a POST is safe to send again then.
    POST_RETRY_STATUSES = [429].freeze
    private_constant :KEY_VARIABLE, :API_KEY, :REQUESTS, :RETRY_STATUSES, :POST_RETRY_STATUSES

    # @param host [String, nil] The instance's address, such as https://name.ottertrail.app.
    #   Defaults to +ENV["OTTERTRAIL_HOST"]+.
    # @param api_key [String, nil] A person's API key, +otk_+ followed by 64 lower-case hex
    #   characters. Defaults to +ENV["OTTERTRAIL_API_KEY"]+.
    # @param timeout [Numeric] The seconds that each try waits to connect, to send, and for the
    #   answer.
    # @raise [TypeError] If an argument has the wrong type.
    # @raise [ArgumentError] If the host, the key, or the timeout is not valid.
    def initialize(host: nil, api_key: nil, timeout: Transport::DEFAULT_TIMEOUT)
      @timeout = Transport.clean_timeout(timeout)
      @uri = Transport.clean_host(host.nil? ? ENV[Transport::HOST_VARIABLE] : host)
      @api_key = clean_api_key(api_key.nil? ? ENV[KEY_VARIABLE] : api_key)
    end

    # Shows the address and the timeout, and never the key.
    def inspect
      "#<#{self.class.name} host=#{origin(@uri).inspect} timeout=#{@timeout}>"
    end

    alias_method :to_s, :inspect

    def pretty_print(printer)
      printer.text(inspect)
    end

    private

    # The messages never include the value: it is a secret.
    def clean_api_key(api_key)
      if api_key.nil? || api_key == ""
        raise ArgumentError,
          "Ottertrail: no API key. Pass api_key:, or set #{KEY_VARIABLE}. Create a key on API keys, in the account's menu."
      end
      raise TypeError, "Ottertrail: the API key must be a string." unless api_key.is_a?(String)
      # ascii_only? is false for bytes that are not valid, so the match never raises an error that
      # could quote the key.
      return api_key if api_key.ascii_only? && API_KEY.match?(api_key)

      raise ArgumentError,
        "Ottertrail: the API key is not valid. Use an API key: otk_ followed by 64 lower-case hex characters."
    end

    # Sends a request, tries again when that is safe, and returns the answer.
    def request(method, path, params = nil)
      target = path
      body = nil
      if method == :get
        query = encode_query(params || {})
        target += "?#{query}" unless query.empty?
      else
        body = encode_body(params)
      end

      attempt = 1
      loop do
        response = begin
          perform(method, target, body)
        rescue *Transport::NETWORK_ERRORS => error
          # A POST may have been done, so only the caller knows whether to send it again.
          raise network_error(error) if method == :post || attempt == Transport::MAX_ATTEMPTS

          pause(Transport.wait(nil, attempt))
          attempt += 1
          next
        end
        status = response.code.to_i
        return read_answer(response, status) if status.between?(200, 299)
        raise api_error(response, status) unless retry?(method, status) && attempt < Transport::MAX_ATTEMPTS

        pause(Transport.wait(response, attempt))
        attempt += 1
      end
    end

    def retry?(method, status)
      (method == :post) ? POST_RETRY_STATUSES.include?(status) : RETRY_STATUSES.include?(status)
    end

    def perform(method, target, body)
      request = REQUESTS.fetch(method).new(target, Transport.headers(@api_key))
      unless body.nil?
        request["Content-Type"] = "application/json"
        request.body = body
      end
      Transport.connect(@uri, @timeout) { |connection| connection.request(request) }
    end

    def pause(seconds)
      sleep(seconds) if seconds.positive?
    end

    # A path parameter, as one segment of the path.
    def segment(value)
      text = case value
      when String then value
      when Integer then value.to_s
      else raise TypeError, "Ottertrail: a path parameter must be a String or an Integer."
      end
      raise ArgumentError, "Ottertrail: a path parameter must not be empty." if text.empty?
      text = utf8(text)
      # . and .. would change the path itself.
      return text.gsub(".", "%2E") if [".", ".."].include?(text)

      URI.encode_www_form_component(text).gsub("+", "%20")
    end

    def utf8(text)
      converted = text.encode(Encoding::UTF_8)
      return converted if converted.valid_encoding?

      raise ArgumentError, "Ottertrail: a path parameter must be valid UTF-8."
    rescue EncodingError
      raise ArgumentError, "Ottertrail: a path parameter must be valid UTF-8."
    end

    # A filter repeats its name for each value of a list, as country=MY&country=SG.
    def encode_query(params)
      raise TypeError, "Ottertrail: the query parameters must be a Hash." unless params.is_a?(Hash)

      pairs = [] # : Array[[String, String]]
      params.each do |name, value|
        key = param_name(name)
        values = value.is_a?(Array) ? value : [value]
        values.each { |item| pairs << [key, query_value(key, item)] unless item.nil? }
      end
      URI.encode_www_form(pairs)
    end

    def param_name(name)
      return name.to_s if name.is_a?(String) || name.is_a?(Symbol)

      raise TypeError, "Ottertrail: a parameter's name must be a String or a Symbol."
    end

    def query_value(name, value)
      case value
      when String, Symbol, Integer, true, false then value.to_s
      when Float
        return value.to_s if value.finite?

        raise ArgumentError, "Ottertrail: the query parameter #{name} must be a finite number."
      else
        raise TypeError,
          "Ottertrail: the query parameter #{name} must be a String, a Symbol, a number, true, " \
          "false, or an Array of them."
      end
    end

    def encode_body(params)
      raise TypeError, "Ottertrail: the body must be a Hash." unless params.is_a?(Hash)

      JSON.generate(params)
    rescue JSON::GeneratorError
      raise ArgumentError, "Ottertrail: the body cannot be written as JSON."
    end

    # Every answer of the API is a JSON object.
    def read_answer(response, status)
      answer = Transport.parse_answer(response)
      return answer unless answer.nil?

      raise APIError.new("Ottertrail: the instance's answer could not be read.", status:)
    end

    def api_error(response, status)
      text, code, message = Transport.refusal(response, status)
      moved = status.between?(300, 399) ? moved_to(response["location"]) : nil
      text += " The instance is at #{moved} now. Use that address as the host." if moved
      APIError.new(text, status:, code:, api_message: message)
    end

    # The origin of a redirect's address, without its path. The client does not follow it, so
    # that the key goes only to the address that the caller chose.
    def moved_to(location)
      uri = location.to_s.ascii_only? ? URI.parse(location.to_s) : nil
      (uri.is_a?(URI::HTTP) && !uri.host.to_s.empty?) ? origin(uri) : nil
    rescue URI::InvalidURIError
      nil
    end

    def origin(uri)
      port = (uri.port == uri.default_port) ? "" : ":#{uri.port}"
      "#{uri.scheme}://#{uri.host}#{port}"
    end

    def network_error(error)
      if error.is_a?(Timeout::Error)
        TimeoutError.new("Ottertrail: the instance did not answer within #{@timeout} seconds.")
      else
        NetworkError.new("Ottertrail: the request could not be sent: #{error.message}")
      end
    end
  end
end

require_relative "operations"
