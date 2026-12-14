# frozen_string_literal: true

require_relative "lib/ottertrail/version"

Gem::Specification.new do |spec|
  spec.name = "ottertrail"
  spec.version = Ottertrail::VERSION
  spec.authors = ["The Ottertrail authors"]
  spec.summary = "Ruby SDK for Ottertrail: sign user IDs, send events from your server, and call the API."
  spec.description = "Signs the IDs of signed-in users with a project's secret key, " \
    "so that Ottertrail can trust the user IDs that a site's tracker sends, sends events " \
    "of signed-in users from your server, and reads and changes an instance's data through " \
    "its API with an API key."
  spec.homepage = "https://github.com/ottertrail/ottertrail-ruby"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => spec.homepage,
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "changelog_uri" => "#{spec.homepage}/releases",
    "documentation_uri" => "#{spec.homepage}#readme",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir.glob(["lib/**/*.rb", "sig/**/*.rbs", "LICENSE", "README.md"], base: __dir__)
  spec.require_paths = ["lib"]
end
