# Load-test data for k6 (see loadtest/README.md). Meant for a dedicated test
# instance: creates a disabled fake forge, a project "loadtest" with one
# public board and synthetic voters, and writes their session cookies for k6.
namespace :gravas do
  namespace :loadtest do
    FORGE_URL = "https://loadtest.invalid"

    desc "Seed load-test voters (VOTERS=500 ISSUES=200 OUT=tmp/loadtest/sessions.json)"
    task seed: :environment do
      if Rails.env.production? && ENV["GRAVAS_LOADTEST"] != "1"
        abort "Refusing to seed load-test data in production without GRAVAS_LOADTEST=1 (use a dedicated test instance)."
      end

      voters = ENV.fetch("VOTERS", "500").to_i
      issue_count = ENV.fetch("ISSUES", "200").to_i
      out = Pathname(ENV.fetch("OUT", Rails.root.join("tmp/loadtest/sessions.json").to_s))
      now = Time.current

      forge = ForgeInstance.find_or_create_by!(base_url: FORGE_URL) do |f|
        f.kind = "gitlab"
        f.name = "Load test (fake)"
        f.client_id = "loadtest"
        f.client_secret = SecureRandom.hex(16)
        f.enabled = false
      end
      repository = Repository.find_or_create_by!(forge_instance: forge, forge_repo_id: "1") do |r|
        r.full_path = "loadtest/issues"
        r.html_url = "#{FORGE_URL}/loadtest/issues"
      end
      Issue.insert_all((1..issue_count).map do |n|
        { repository_id: repository.id, forge_issue_id: n.to_s, number: n, title: "Load test issue #{n}",
          state: "open", html_url: "#{FORGE_URL}/loadtest/issues/#{n}", forge_updated_at: now, created_at: now, updated_at: now }
      end, unique_by: %i[repository_id forge_issue_id])

      project = Project.find_or_create_by!(slug: "loadtest") { it.name = "Load test" }
      project.repositories << repository unless project.repositories.include?(repository)
      board = project.boards.find_or_create_by!(name: "Load test") { it.visibility = "public" }
      BoardMaterializer.new(board).call

      existing = User.where("name LIKE 'Load voter %'").count
      if existing < voters
        User.insert_all((existing + 1..voters).map { { name: "Load voter #{it}", created_at: now, updated_at: now } })
      end
      users = User.where("name LIKE 'Load voter %'").order(:id).limit(voters)

      key = Rails.application.config.session_options.fetch(:key)
      sessions = users.map { { user_id: it.id, cookie: session_cookie(key, it.id) } }
      out.dirname.mkpath
      out.write(JSON.pretty_generate({ project: project.slug, board: board.id, cookie_name: key, sessions: }))
      puts "#{sessions.size} voters, #{board.reload.issues_count} issues on board #{board.id}; sessions in #{out}"
    end

    desc "Remove all load-test data"
    task clean: :environment do
      users = User.where("name LIKE 'Load voter %'")
      project = Project.find_by(slug: "loadtest")
      Vote.where(voter_id: users.select(:id)).delete_all
      project&.destroy!
      users.delete_all
      if (forge = ForgeInstance.find_by(base_url: FORGE_URL))
        Repository.where(forge_instance: forge).find_each { it.issues.delete_all && it.destroy! }
        forge.destroy!
      end
      puts "Load-test data removed."
    end

    # An encrypted Rails session cookie logging in the user, as the cookie
    # store writes it.
    def session_cookie(key, user_id)
      request = ActionDispatch::Request.new(Rails.application.env_config.dup)
      request.cookie_jar.encrypted[key] = { value: { "user_id" => user_id, "session_id" => SecureRandom.hex(16) } }
      Rack::Utils.escape(request.cookie_jar[key])
    end
  end
end
