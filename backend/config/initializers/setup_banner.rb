# While first-run setup is incomplete, web processes log the setup code so the
# operator can unlock the wizard (`docker compose logs web | grep -i setup`).
Rails.application.config.after_initialize do
  next unless defined?(Rails::Server) && !Rails.env.test?

  begin
    if Setup.required?
      Rails.logger.warn("Gravas setup is not complete. Open the web interface and enter the setup code: #{Setup.code}")
      $stdout.puts("Gravas setup code: #{Setup.code}") unless Rails.env.production?
    end
  rescue ActiveRecord::ActiveRecordError, PG::Error => e
    Rails.logger.warn("Could not check setup state: #{e.class}")
  end
end
