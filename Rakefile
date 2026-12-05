# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"
require "standard/rake"

Minitest::TestTask.create

desc "Check the types of lib/ against sig/"
task :steep do
  sh "steep", "check"
end

task default: %i[standard steep test]
