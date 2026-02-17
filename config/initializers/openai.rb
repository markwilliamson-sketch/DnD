Rails.application.configure do
  config.x.openai.api_key = ENV["OPENAI_API_KEY"]
  config.x.openai.model = ENV.fetch("OPENAI_MODEL", "gpt-4.1-mini")
  config.x.openai.image_model = ENV.fetch("OPENAI_IMAGE_MODEL", "dall-e-3")
  config.x.openai.image_size = ENV.fetch("OPENAI_IMAGE_SIZE", "1024x1024")
  config.x.openai.generate_images_during_ingestion = begin
    raw = ENV.fetch("INGEST_GENERATE_IMAGES", "true").to_s.downcase
    %w[1 true yes on].include?(raw)
  end

  if config.x.openai.api_key.blank?
    Rails.logger.warn("OPENAI_API_KEY is not set. OpenAI-powered generation will be unavailable.")
  end
end
