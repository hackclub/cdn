Rails.application.routes.draw do
  match "/:status", to: "error_pages#show", via: :all, constraints: { status: /[45]\d\d/ }, format: false

  namespace :admin do
    get "search", to: "search#index"
    resources :users, only: [ :show, :update, :destroy ]
    resources :uploads, only: [ :destroy ]
    resources :api_keys, only: [ :destroy ]
  end

  delete "/logout", to: "sessions#destroy", as: :logout
  get "/login", to: "static_pages#login", as: :login
  root "static_pages#home", as: :root
  post "/auth/hack_club", as: :hack_club_auth
  get "/auth/hack_club/callback", to: "sessions#create"
  get "/auth/failure", to: "sessions#failure"

  resources :uploads, only: [ :index, :create, :update, :destroy ] do
    collection do
      delete :destroy_batch
      get :activity_ribbon
    end
  end

  resources :api_keys, only: [ :index, :create, :destroy ]

  namespace :api do
    post "privacy/delete", to: "privacy#delete"
    post "privacy/export", to: "privacy#export"
    namespace :v4 do
      get "me", to: "users#show"
      post "upload", to: "uploads#create"
      post "uploads", to: "uploads#create_batch"
      post "upload_from_url", to: "uploads#create_from_url"
      patch "uploads/:id/rename", to: "uploads#rename", as: :upload_rename
      delete "uploads/batch", to: "uploads#destroy_batch", as: :uploads_batch_delete
      delete "upload/:id", to: "uploads#destroy"
      post "revoke", to: "api_keys#revoke"
    end
  end

  get "/openapi", to: "open_api#show", as: :openapi, defaults: { format: :json }
  get "/api/openapi", to: "open_api#show", as: :api_openapi, defaults: { format: :json }

  # Machine-readable discovery files for agents and crawlers.
  get "/llms.txt", to: "llms#show", as: :llms_txt, format: false
  get "/sitemap.xml", to: "sitemaps#show", as: :sitemap, format: false

  get "/docs", to: redirect("/docs/getting-started")
  get "/docs/:id", to: "docs#show", as: :doc
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"

  # Rescue endpoint to find uploads by original URL
  get "/rescue/export", to: "rescue_exports#show", format: false
  get "/rescue", to: "external_uploads#rescue", as: :rescue_upload

  # Slack events webhook
  namespace :slack do
    post "events", to: "events#create"
  end

  # External upload redirects (must be last to avoid conflicts)
  match "/:id/*filename", to: "external_uploads#preflight", via: :options, constraints: { id: /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/ }
  get "/:id/*filename", to: "external_uploads#show", constraints: { id: /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/ }, as: :external_upload

  match "/api(/*path)", to: "errors#not_found", via: :all, format: false
  match "*path", to: "errors#not_found", via: :all, format: false,
    constraints: ->(request) { request.format == :json && !request.path.start_with?("/rails/") }
end
