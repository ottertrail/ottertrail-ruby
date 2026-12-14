# frozen_string_literal: true

require "json"

# Makes the methods of Ottertrail::Client from the API's OpenAPI file, test/openapi.json: one
# method for each operation, in lib/ottertrail/operations.rb, with its types in
# sig/ottertrail/operations.rbs. `bundle exec rake generate` runs it. The tests check that both
# files are what it makes.
module OperationsGenerator
  ROOT = File.expand_path("..", __dir__)
  SPEC = File.join(ROOT, "test", "openapi.json")
  RUBY = File.join(ROOT, "lib", "ottertrail", "operations.rb")
  RBS = File.join(ROOT, "sig", "ottertrail", "operations.rbs")
  HTTP_METHODS = %w[get put post delete patch].freeze
  WIDTH = 100

  Operation = Data.define(
    :name, :http_method, :path, :path_params, :params, :summary, :description, :url, :write
  )

  def self.write
    spec = JSON.parse(File.read(SPEC))
    File.write(RUBY, ruby(spec))
    File.write(RBS, rbs(spec))
  end

  def self.operations(spec)
    spec.fetch("paths").flat_map do |path, item|
      item.slice(*HTTP_METHODS).map { |http_method, operation| operation_of(path, http_method, operation) }
    end
  end

  def self.operation_of(path, http_method, operation)
    names = path.scan(/\{(\w+)\}/).flatten
    params = if operation.key?("requestBody")
      :body
    elsif operation.fetch("parameters", []).any? { |param| query?(param) }
      :query
    end
    Operation.new(
      name: operation.fetch("operationId"),
      http_method:,
      path:,
      path_params: names,
      params:,
      summary: operation.fetch("summary"),
      description: operation.fetch("description", ""),
      url: operation.fetch("externalDocs").fetch("url"),
      write: operation["x-ottertrail-access"] == "write"
    )
  end

  # A shared parameter, as a filter, is a reference. Every one of them is in the query.
  def self.query?(param)
    param.key?("$ref") || param["in"] == "query"
  end

  def self.snake(name)
    name.gsub(/([a-z0-9])([A-Z])/, '\1_\2').downcase
  end

  def self.header(comment)
    "#{comment} This file is generated from test/openapi.json by script/generate_operations.rb.\n" \
      "#{comment} Do not change it by hand: change the script or the file, then run `bundle exec rake generate`.\n"
  end

  def self.ruby(spec)
    methods = operations(spec).map { |operation| ruby_method(operation) }
    <<~RUBY
      # frozen_string_literal: true

      #{header("#").chomp}

      module Ottertrail
        class Client
      #{methods.join("\n")}  end
      end
    RUBY
  end

  def self.ruby_method(operation)
    args = operation.path_params.map { |name| snake(name) }
    args << "query = {}" if operation.params == :query
    args << "body" if operation.params == :body
    path = operation.path.gsub(/\{(\w+)\}/) { "\#{segment(#{snake($1)})}" }
    call = "request(:#{operation.http_method}, \"#{path}\""
    call += ", #{operation.params}" if operation.params
    lines = comment(operation, "    #")
    lines << "    def #{operation.name}#{"(#{args.join(", ")})" unless args.empty?}"
    lines << "      #{call})"
    lines << "    end"
    lines.join("\n") + "\n"
  end

  def self.rbs(spec)
    methods = operations(spec).map { |operation| rbs_method(operation) }
    <<~RBS
      #{header("#").chomp}

      module Ottertrail
        class Client
      #{methods.join("\n")}  end
      end
    RBS
  end

  def self.rbs_method(operation)
    args = operation.path_params.map { |name| "path_value #{snake(name)}" }
    args << "?query query" if operation.params == :query
    args << "body body" if operation.params == :body
    lines = comment(operation, "    #")
    lines << "    def #{operation.name}: (#{args.join(", ")}) -> answer"
    lines.join("\n") + "\n"
  end

  # The summary, the description, the access that it needs, and the link to its page.
  def self.comment(operation, prefix)
    text = ["#{operation.summary}."]
    text << "" << operation.description unless operation.description.empty?
    text << "" << "Needs an API key with Read and write." if operation.write
    text << "" << operation.url
    text.flat_map { |paragraph| wrap(paragraph, WIDTH - prefix.length - 1) }
      .map { |line| line.empty? ? prefix : "#{prefix} #{line}" }
  end

  def self.wrap(text, width)
    return [""] if text.empty?

    text.split(" ").each_with_object([+""]) do |word, lines|
      if lines.last.empty?
        lines.last << word
      elsif lines.last.length + 1 + word.length > width
        lines << word.dup
      else
        lines.last << " " << word
      end
    end
  end
end

OperationsGenerator.write if $PROGRAM_NAME == __FILE__
