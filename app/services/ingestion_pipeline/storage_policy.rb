module IngestionPipeline
  class StoragePolicy
    class << self
      def max_bytes
        Rails.configuration.x.storage_policy.ingestion_artifact_max_bytes
      end

      def warning_bytes
        Rails.configuration.x.storage_policy.ingestion_artifact_warn_bytes
      end

      def redaction_version
        Rails.configuration.x.storage_policy.ingestion_artifact_redaction_version
      end
    end
  end
end
