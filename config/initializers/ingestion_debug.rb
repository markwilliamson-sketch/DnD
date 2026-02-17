Rails.application.configure do
  raw_value = ENV.fetch("INGEST_DEBUG", "false").to_s.downcase
  config.x.ingestion.debug = %w[1 true yes on].include?(raw_value)
end
