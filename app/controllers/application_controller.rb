class ApplicationController < ActionController::Base
  helper_method :openai_configured?

  private

  def openai_configured?
    Rails.configuration.x.openai.api_key.present?
  end
end
