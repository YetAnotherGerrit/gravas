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

  factory :identity do
    user
    forge_instance
    sequence(:forge_uid) { |n| (1000 + n).to_s }
    sequence(:login) { |n| "login#{n}" }
    access_token { "token" }
  end
end
