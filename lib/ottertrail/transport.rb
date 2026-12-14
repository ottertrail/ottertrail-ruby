# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

module Ottertrail
  # What Ottertrail.track and Ottertrail::Client share: the instance's address, the timeout, the
  # connection, the waits between tries, and the instance's answers.
  module Transport
    HOST_VARIABLE = "OTTERTRAIL_HOST"
    LOCAL_HOSTS = %w[localhost 127.0.0.1 [::1]].freeze
    DEFAULT_TIMEOUT = 10
    MAX_ATTEMPTS = 3
    # The waits before the second and the third try, when the instance does not say.
    RETRY_WAITS = [1, 2].freeze
    MAX_RETRY_AFTER = 30
    # A broken answer counts too: a proxy or a dropped connection can cut it.
    NETWORK_ERRORS = [
      IOError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError,
      Net::HTTPBadResponse, Net::ProtocolError
    ].freeze

    def self.clean_timeout(timeout)
      seconds = case timeout
      when Integer, Float, Rational then timeout.to_f
      else raise TypeError, "Ottertrail: the timeout must be a number of seconds."
      end
      return seconds if seconds.positive? && seconds.finite?

      raise ArgumentError, "Ottertrail: the timeout must be a number of seconds above 0."
    end

    def self.clean_host(host)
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

    def self.parse_host(host)
      host.ascii_only? ? URI.parse(host) : nil
    rescue URI::InvalidURIError
      nil
    end

    def self.host_problem(text, uri)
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

    # Opens a connection to the instance, and passes it to the block.
    def self.connect(uri, timeout, &)
      http = Net::HTTP.new(uri.hostname.to_s, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = timeout
      http.read_timeout = timeout
      http.write_timeout = timeout
      http.ssl_timeout = timeout
      # The tries are counted by the caller, with the waits that the instance asks for.
      http.max_retries = 0
      http.start(&)
    end

    # The headers of every request. The key goes only in Authorization.
    def self.headers(key)
      {
        "Authorization" => "Bearer #{key}",
        "Accept" => "application/json",
        "User-Agent" => "ottertrail-ruby/#{VERSION}"
      }
    end

    # Seconds as digits, at most MAX_RETRY_AFTER. Nil for anything else, such as a date.
    def self.retry_after(value)
      text = value.to_s.strip
      return nil unless /\A\d{1,9}\z/.match?(text)

      [text.to_i, MAX_RETRY_AFTER].min
    end

    # The wait before the try after +attempt+.
    def self.wait(response, attempt)
      (response && retry_after(response["retry-after"])) || RETRY_WAITS.fetch(attempt - 1)
    end

    # The instance's refusal: the message of the error to raise, the code, and the instance's text.
    def self.refusal(response, status)
      answer = parse_answer(response)
      code = answer && answer["error"]
      code = nil unless code.is_a?(String)
      message = answer && answer["message"]
      message = nil unless message.is_a?(String)
      text = "Ottertrail: the instance answered #{status}"
      text += " #{code}" if code
      text += message ? ": #{message}" : "."
      [text, code, message]
    end

    def self.parse_answer(response)
      return nil unless response["content-type"].to_s.downcase.start_with?("application/json")

      answer = JSON.parse(response.body.to_s)
      answer.is_a?(Hash) ? answer : nil
    rescue JSON::ParserError
      nil
    end
  end
  private_constant :Transport
end
