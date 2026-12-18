FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "User #{n}" }

    trait :admin do
      instance_admin { true }
    end
  end

  factory :forge_instance do
    kind { "github" }
    name { "GitHub" }
    base_url { "https://github.com" }
    client_id { "Iv1.client" }
    client_secret { "client-secret" }
    app_id { 4242 }
    app_slug { "gravas-test" }
    private_key { "-----BEGIN RSA PRIVATE KEY-----\nfake\n-----END RSA PRIVATE KEY-----" }
    webhook_secret { "hook-secret" }

    trait :gitlab do
      kind { "gitlab" }
      name { "GitLab Example" }
      base_url { "https://gitlab.example.org" }
      client_id { "gl-client" }
      app_id { nil }
      app_slug { nil }
      private_key { nil }
      webhook_secret { nil }
    end
  end

  factory :project do
    sequence(:name) { |n| "Project #{n}" }
  end

  factory :repository do
    forge_instance { ForgeInstance.find_by(base_url: "https://github.com") || association(:forge_instance) }
    sequence(:forge_repo_id) { |n| (5000 + n).to_s }
    sequence(:full_path) { |n| "acme/repo#{n}" }
    html_url { "https://github.com/#{full_path}" }
    installation_id { 77 }
  end

  factory :issue do
    repository
    sequence(:forge_issue_id) { |n| (90_000 + n).to_s }
    sequence(:number) { |n| n }
    sequence(:title) { |n| "Issue #{n}" }
    state { "open" }
    html_url { "https://github.com/acme/app/issues/#{number}" }
    forge_updated_at { Time.current }
  end

  factory :board do
    project
    sequence(:name) { |n| "Board #{n}" }
    prompt { "Which should we tackle first?" }
  end

  factory :identity do
    user
    forge_instance
    sequence(:forge_uid) { |n| (1000 + n).to_s }
    sequence(:login) { |n| "login#{n}" }
    access_token { "token" }
  end
end
