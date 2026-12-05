# frozen_string_literal: true

require "json"
require "socket"

# An HTTP server on 127.0.0.1 that records each request and gives the answers it was told, one
# for each request, and the last one again after them. The answer :hang reads the request and
# never answers, and :close closes the connection without an answer.
class TestServer
  Request = Struct.new(:method, :target, :headers, :body, :raw)

  def self.json(status, body, headers = {})
    [status, {"Content-Type" => "application/json; charset=utf-8"}.merge(headers), JSON.generate(body)]
  end

  def self.stored(stored = 1, too_old = 0, ignored = 0)
    json(202, {stored:, tooOld: too_old, ignored:})
  end

  def initialize(*answers)
    @answers = answers.empty? ? [self.class.stored] : answers
    @requests = []
    @mutex = Mutex.new
    @server = TCPServer.new("127.0.0.1", 0)
    @threads = []
    @acceptor = Thread.new { accept }
  end

  def host
    "http://127.0.0.1:#{@server.addr[1]}"
  end

  def requests
    @mutex.synchronize { @requests.dup }
  end

  def close
    @acceptor.kill
    @threads.each(&:kill)
    @server.close
  end

  private

  def accept
    loop do
      client = @server.accept
      @threads << Thread.new(client) { |socket| handle(socket) }
    end
  end

  def handle(socket)
    request = read_request(socket)
    answer = @mutex.synchronize do
      @requests << request
      @answers[[@requests.length, @answers.length].min - 1]
    end
    case answer
    when :hang then sleep 10
    when :close then nil
    else write_answer(socket, *answer)
    end
  ensure
    socket.close
  end

  def read_request(socket)
    raw = +""
    line = socket.gets.to_s
    raw << line
    method, target = line.split(" ")
    headers = {}
    while (header = socket.gets) && header != "\r\n"
      raw << header
      name, value = header.split(":", 2)
      headers[name.downcase] = value.to_s.strip
    end
    raw << "\r\n"
    body = socket.read(headers.fetch("content-length", "0").to_i).to_s
    raw << body
    Request.new(method:, target:, headers:, body:, raw:)
  end

  def write_answer(socket, status, headers, body)
    lines = ["HTTP/1.1 #{status} Answer", "Content-Length: #{body.bytesize}", "Connection: close"]
    headers.each { |name, value| lines << "#{name}: #{value}" }
    socket.write("#{lines.join("\r\n")}\r\n\r\n#{body}")
  end
end
