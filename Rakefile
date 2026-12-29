require "bundler/gem_tasks"

require "rake"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec) do |t|
  t.pattern = Dir.glob("spec/**/*_spec.rb")
  t.rspec_opts = "--format documentation"
end

desc "Build the documentation site from docs/ into _site"
task :docs do
  ENV["JEKYLL_ENV"] = "production"
  # the site has no plugins; without this Jekyll would Bundler.setup the gem's
  # own Gemfile and pull protobuf dependencies into a documentation build
  ENV["JEKYLL_NO_BUNDLER_REQUIRE"] = "true"
  sh "jekyll build --source docs --destination _site"
end

task default: :spec
