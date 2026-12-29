
lib = File.expand_path("../lib", __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "ib/version"

Gem::Specification.new do |spec|
  spec.name          = "ib-api"
  spec.version       = IB::VERSION
  spec.authors       = ["Hartmut Bischoff"]
  spec.email         = ["topofocus@gmail.com"]
  spec.license       = "MIT"

  spec.summary       = %q{Ruby Implementation of the Interactive Brokers TWS API}
  spec.description   = %q{Ruby Implementation of the Interactive Brokers TWS API}
  spec.homepage      = "https://github.com/ib-ruby"
  spec.required_ruby_version = ">= 3.0"

  # Prevent pushing this gem to RubyGems.org. To allow pushes either set the 'allowed_push_host'
  # to allow pushing to a single host or delete this section to allow pushing to any host.
  if spec.respond_to?(:metadata)
#    spec.metadata["allowed_push_host"] = "TODO: Set to 'http://mygemserver.com'"

    spec.metadata["homepage_uri"] = spec.homepage
    spec.metadata["source_code_uri"] = "https://github.com/ib-ruby/ib-api"
#    spec.metadata["changelog_uri"] = "https://github.com/ib-ruby/ib-api/CHANGELOG.md"
  else
    raise "RubyGems 2.0 or newer is required to protect against " \
      "public gem pushes."
  end

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  # docs/ is the source of https://ib-ruby.github.io/ib-api/ and is not loadable code.
  spec.files         = Dir.chdir(File.expand_path('..', __FILE__)) do
    `git ls-files -z`.split("\x0").reject { |f| f.match(%r{^(test|spec|features|docs)/}) } +
      Dir["lib/ib/protobuf/**/*"].select { |file| File.file?(file) }
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_development_dependency "bundler", ">= 2.0"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.0"
  spec.add_dependency 'activesupport', '~> 7.0'
  spec.add_dependency 'activemodel', '~> 7.0'
  spec.add_dependency 'ox', '~> 2.14'
  spec.add_dependency 'terminal-table', '~> 3.0'
  spec.add_dependency 'zeitwerk', '~> 2.6'
  spec.add_dependency 'workflow', '~> 3.1'
  spec.add_dependency 'logger'
  spec.add_dependency 'pathname'
  spec.add_dependency 'ostruct'
  spec.add_dependency 'csv'
  spec.add_dependency 'date'
  spec.add_dependency 'time'
  spec.add_dependency 'json'
  spec.add_dependency 'yaml'
  spec.add_dependency 'securerandom'
  spec.add_dependency 'rexml', '~> 3.4'
  spec.add_dependency 'google-protobuf', '4.36.2'
  spec.add_development_dependency 'grpc-tools', '1.86.0'
  spec.add_development_dependency 'rb-readline'

end
