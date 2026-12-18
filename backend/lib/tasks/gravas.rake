namespace :gravas do
  desc "Block until the database is reachable and has no pending migrations (GRAVAS_MIGRATION_TIMEOUT, default 300 s)"
  task wait_for_migrations: :environment do
    timeout = ENV.fetch("GRAVAS_MIGRATION_TIMEOUT", "300").to_i
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    last_state = nil

    loop do
      state =
        begin
          ActiveRecord::Base.connection_pool.migration_context.needs_migration? ? :pending : :ready
        rescue ActiveRecord::ActiveRecordError, PG::Error => e
          ActiveRecord::Base.connection_pool.disconnect!
          "#{e.class}: #{e.message.lines.first&.strip}"
        end

      break if state == :ready

      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        abort "gravas:wait_for_migrations: gave up after #{timeout}s (#{state})"
      end
      if state != last_state
        puts "gravas:wait_for_migrations: waiting (#{state == :pending ? 'migrations pending' : state})"
        last_state = state
      end
      sleep 2
    end
  end
end

namespace :gravas do
  desc "Print the code that unlocks the first-run setup wizard"
  task setup_code: :environment do
    if Setup.required?
      puts Setup.code
    else
      puts "Setup is complete; the setup wizard is only available to instance admins."
    end
  end
end
