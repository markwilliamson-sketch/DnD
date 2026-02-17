require "json"
require "time"

module IngestionPipeline
  class DebugLogger
    PREVIEW_LIMIT = 800

    def initialize(ingestion_run)
      @ingestion_run = ingestion_run
    end

    def enabled?
      Rails.configuration.x.ingestion.debug
    end

    def log(event, payload = {})
      return unless enabled?

      envelope = {
        ts: Time.current.iso8601(3),
        event: event.to_s,
        run_id: ingestion_run.id,
        campaign_id: ingestion_run.campaign_id,
        source_document_id: ingestion_run.source_document_id,
        payload: normalize(payload)
      }

      line = "[INGEST_DEBUG] #{JSON.generate(envelope)}"
      $stdout.puts(line)
      $stdout.flush
      Rails.logger.info(line)
    rescue StandardError => error
      Rails.logger.error("[INGEST_DEBUG] log_error=#{error.class}: #{error.message}")
    end

    private

    attr_reader :ingestion_run

    def normalize(payload)
      payload.each_with_object({}) do |(key, value), out|
        out[key] = normalize_value(value)
      end
    end

    def normalize_value(value)
      case value
      when String
        truncate(value)
      when Array
        value.first(10).map { |item| normalize_value(item) }
      when Hash
        value.each_with_object({}) do |(inner_key, inner_value), out|
          out[inner_key] = normalize_value(inner_value)
        end
      else
        value
      end
    end

    def truncate(value)
      return value if value.length <= PREVIEW_LIMIT

      "#{value[0, PREVIEW_LIMIT]}...[truncated #{value.length - PREVIEW_LIMIT} chars]"
    end
  end
end
