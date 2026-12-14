# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"
require "standard/rake"

Minitest::TestTask.create

desc "Check the types of lib/ against sig/"
task :steep do
  sh "steep", "check"
end

desc "Make the methods of Ottertrail::Client again from test/openapi.json"
task :generate do
  ruby "script/generate_operations.rb"
end

desc "Copy the API's newest OpenAPI file from https://ottertrail.dev/openapi.json to test/openapi.json"
task :update_openapi do
  require "json"
  require "net/http"
  response = Net::HTTP.get_response(URI("https://ottertrail.dev/openapi.json"))
  abort "The OpenAPI file could not be read: HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
  # Parsing it first keeps a broken file out of the repository.
  File.write("test/openapi.json", "#{JSON.pretty_generate(JSON.parse(response.body))}\n")
end

task default: %i[standard steep test]
