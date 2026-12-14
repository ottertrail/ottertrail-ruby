# frozen_string_literal: true

require "test_helper"
require "test_server"
require_relative "../script/generate_operations"

# Keeps Ottertrail::Client in step with the API's OpenAPI file, test/openapi.json.
class OperationsTest < Minitest::Test
  KEY = "otk_#{"0123456789abcdef" * 4}"
  SPEC = JSON.parse(File.read(File.expand_path("openapi.json", __dir__)))
  HTTP_METHODS = %w[get put post delete patch].freeze
  OWN_METHODS = %i[inspect to_s pretty_print].freeze

  def operations
    SPEC.fetch("paths").flat_map do |path, item|
      item.slice(*HTTP_METHODS).map { |method, operation| [operation, method, path] }
    end
  end

  def test_the_spec_has_76_operations_and_keys_never_delete
    assert_equal 76, operations.length
    refute(operations.any? { |_operation, method, _path| method == "delete" })
  end

  def test_every_method_is_an_operation_and_every_operation_is_a_method
    names = operations.map { |operation, _method, _path| operation.fetch("operationId").to_sym }
    assert_equal names.length, names.uniq.length
    assert_equal names.sort, (Ottertrail::Client.public_instance_methods(false) - OWN_METHODS).sort
  end

  def test_each_method_sends_its_http_method_and_path
    server = TestServer.new(TestServer.json(200, {}))
    client = Ottertrail::Client.new(host: server.host, api_key: KEY)
    operations.each_with_index do |(operation, method, path), index|
      name = operation.fetch("operationId")
      values = path.scan(/\{(\w+)\}/).flatten.map { |param| "#{param}-#{index}" }
      params = operation.key?("requestBody") ? [{}] : []
      client.public_send(name, *values, *params)

      request = server.requests.fetch(index)
      assert_equal method.upcase, request.method, name
      assert_equal path.gsub(/\{(\w+)\}/) { "#{$1}-#{index}" }, request.target, name
    end
  ensure
    server&.close
  end

  def test_query_parameters_are_optional_and_a_body_is_required
    operations.each do |operation, _method, path|
      method = Ottertrail::Client.instance_method(operation.fetch("operationId"))
      path_params = path.scan(/\{\w+\}/).length
      kinds = method.parameters.map(&:first)
      expected = [:req] * path_params
      if operation.key?("requestBody")
        expected << :req
      elsif operation.fetch("parameters", []).any? { |param| param.key?("$ref") || param["in"] == "query" }
        expected << :opt
      end
      assert_equal expected, kinds, operation.fetch("operationId")
    end
  end

  def test_the_generated_files_are_up_to_date
    message = "Run `bundle exec rake generate`."
    assert_equal OperationsGenerator.ruby(SPEC), File.read(OperationsGenerator::RUBY), message
    assert_equal OperationsGenerator.rbs(SPEC), File.read(OperationsGenerator::RBS), message
  end

  def test_each_method_links_to_its_page
    source = File.read(OperationsGenerator::RUBY)
    operations.each do |operation, _method, _path|
      url = operation.fetch("externalDocs").fetch("url")
      assert_match(/# #{Regexp.escape(url)}\n    def #{operation.fetch("operationId")}\b/, source)
    end
  end
end
