ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

# Docker/Swarm secrets: FOO_FILE=/run/secrets/foo sets FOO to the file's content.
# Done here (not in the container entrypoint) so every Rails process gets them,
# including `docker compose exec web bin/rails ...`, which bypasses the entrypoint.
ENV.keys.grep(/\A[A-Z0-9_]+_FILE\z/).each do |name|
  target = name.delete_suffix("_FILE")
  next if ENV[target] && !ENV[target].empty?

  path = ENV[name]
  begin
    ENV[target] = File.read(path).strip
  rescue SystemCallError => e
    abort "#{name}=#{path}: #{e.message}"
  end
end

require "bundler/setup" # Set up gems listed in the Gemfile.
require "bootsnap/setup" # Speed up boot time by caching expensive operations.
