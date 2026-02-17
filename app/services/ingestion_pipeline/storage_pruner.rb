require "ostruct"

module IngestionPipeline
  class StoragePruner
    DELETE_PRIORITY = {
      "raw_text_page" => 0,
      "ocr_text_page" => 0,
      "generated_image" => 0,
      "timing_report" => 1,
      "llm_request" => 2,
      "llm_response" => 2,
      "validation_report" => 3,
      "parser_error" => 4
    }.freeze

    def self.current_usage_bytes
      IngestionArtifact.sum(:size_bytes)
    end

    def self.warning_threshold_reached?
      current_usage_bytes >= StoragePolicy.warning_bytes
    end

    def initialize(preserve_run_id: nil)
      @preserve_run_id = preserve_run_id
    end

    def ensure_capacity!(incoming_bytes:)
      incoming_bytes = incoming_bytes.to_i
      return if incoming_bytes <= 0

      projected = self.class.current_usage_bytes + incoming_bytes
      return if projected <= StoragePolicy.max_bytes

      projected = prune_oldest_runs(projected)
      return if projected <= StoragePolicy.max_bytes

      prune_within_preserved_run(projected)
    end

    private

    attr_reader :preserve_run_id

    def prune_oldest_runs(projected)
      bytes = projected
      runs_with_bytes.each do |run_snapshot|
        break if bytes <= StoragePolicy.max_bytes
        next if run_snapshot.bytes_total.zero?

        IngestionRun.find(run_snapshot.id).destroy!
        bytes -= run_snapshot.bytes_total
      end
      bytes
    end

    def runs_with_bytes
      scope = IngestionRun.left_joins(:ingestion_artifacts)
      scope = scope.where.not(id: preserve_run_id) if preserve_run_id.present?

      scope
        .group("ingestion_runs.id")
        .select("ingestion_runs.id, COALESCE(SUM(ingestion_artifacts.size_bytes), 0) AS bytes_total")
        .order("ingestion_runs.created_at ASC")
        .map { |row| OpenStruct.new(id: row.id, bytes_total: row.attributes["bytes_total"].to_i) }
    end

    def prune_within_preserved_run(projected)
      return if preserve_run_id.blank?

      bytes = projected
      run = IngestionRun.find_by(id: preserve_run_id)
      return if run.blank?

      candidates = run.ingestion_artifacts.sort_by do |artifact|
        [DELETE_PRIORITY.fetch(artifact.artifact_kind, 1), artifact.created_at]
      end

      candidates.each do |artifact|
        break if bytes <= StoragePolicy.max_bytes

        bytes -= artifact.size_bytes.to_i
        artifact.destroy!
      end

      run.refresh_artifact_bytes!
    end
  end
end
