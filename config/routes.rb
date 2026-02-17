require "resque/server"

Rails.application.routes.draw do
  root "campaigns#index"

  resources :campaigns, only: [:index, :show, :create] do
    resources :source_documents, only: [:create] do
      post :retry_failed, on: :member
    end
    resources :ingestion_runs, only: [:index, :show] do
      get :download_failure_bundle, on: :member
    end
  end

  mount Resque::Server.new, at: "/resque"

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Defines the root path route ("/")
  # root "posts#index"
end
