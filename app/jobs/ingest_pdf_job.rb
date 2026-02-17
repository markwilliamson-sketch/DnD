class IngestPdfJob
  extend Resque::Plugins::Retry

  @queue = :ingestion
  @retry_limit = 3
  @retry_delay = 60

  def self.perform(source_document_id, ingestion_run_id = nil)
    debug_enabled = Rails.configuration.x.ingestion.debug
    source_document = SourceDocument.find(source_document_id)
    ingestion_run = if ingestion_run_id.present?
      IngestionRun.find(ingestion_run_id)
    else
      source_document.ingestion_runs.create!(
        campaign: source_document.campaign,
        status: "queued",
        redaction_version: IngestionPipeline::StoragePolicy.redaction_version
      )
    end

    if debug_enabled
      $stdout.puts(
        "[INGEST_DEBUG] #{{
          event: "job_started",
          source_document_id: source_document.id,
          ingestion_run_id: ingestion_run.id
        }.to_json}"
      )
      $stdout.flush
    end

    IngestionPipeline::Runner.new(
      source_document: source_document,
      ingestion_run: ingestion_run
    ).call
  rescue StandardError => error
    $stdout.puts(
      "[INGEST_DEBUG] #{{
        event: "job_failed",
        source_document_id: source_document_id,
        ingestion_run_id: ingestion_run_id,
        error_class: error.class.name,
        error_message: error.message
      }.to_json}"
    )
    $stdout.flush
    raise
  end
end
