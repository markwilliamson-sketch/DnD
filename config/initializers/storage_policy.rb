Rails.application.configure do
  config.x.storage_policy.ingestion_artifact_max_bytes = 100.gigabytes
  config.x.storage_policy.ingestion_artifact_warn_bytes = 80.gigabytes
  config.x.storage_policy.ingestion_artifact_redaction_version = "v1"
end
