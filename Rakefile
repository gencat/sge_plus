# frozen_string_literal: true

# Add your own tasks in files placed in lib/tasks ending in .rake,
# for example lib/tasks/capistrano.rake, and they will automatically be available to Rake.

require_relative "config/application"

if Gem.loaded_specs.has_key?("decidim") && !defined?(Decidim::ParticipatoryProcesses)
  abort "The decidim metagem is available but its modules are not loaded. " \
        "Run full-module tasks through `bin/full_decidim`."
end

gem_manager_available = $LOAD_PATH.any? do |path|
  File.file?(File.join(path, "decidim/gem_manager.rb"))
end

unless gem_manager_available
  core_tasks = Decidim::Core::Engine.paths["lib/tasks"]
  Decidim::Core::Engine.paths.add(
    "lib/tasks",
    with: core_tasks.to_ary,
    glob: core_tasks.glob,
    exclude: ["decidim_shakapacker_tasks.rake"]
  )
end

Rails.application.load_tasks

unless gem_manager_available
  message = "Decidim's upgrade tasks require all Decidim modules. " \
            "Run them through `bin/full_decidim`, e.g. `bin/full_decidim decidim:upgrade`."

  Rake::Task["decidim:upgrade"].clear.enhance { abort message }
  %w(decidim:shakapacker:install decidim:upgrade:shakapacker decidim:upgrade:shakapacker_npm).each do |name|
    task(name) { abort message }
  end
end
