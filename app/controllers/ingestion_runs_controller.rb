class IngestionRunsController < ApplicationController
  before_action :set_campaign
  before_action :set_ingestion_run, only: [:show, :download_failure_bundle]

  def index
    @ingestion_runs = @campaign.ingestion_runs.recent_first.includes(:source_document)
  end

  def show
    @artifacts_by_stage = @ingestion_run.ingestion_artifacts
      .includes(artifact_file_attachment: :blob)
      .order(created_at: :asc)
      .group_by(&:stage)
  end

  def download_failure_bundle
    payload = {
      ingestion_run: {
        id: @ingestion_run.id,
        status: @ingestion_run.status,
        started_at: @ingestion_run.started_at,
        finished_at: @ingestion_run.finished_at,
        failure_stage: @ingestion_run.failure_stage,
        failure_reason: @ingestion_run.failure_reason,
        artifact_bytes_total: @ingestion_run.artifact_bytes_total
      },
      artifacts: @ingestion_run.ingestion_artifacts.order(:created_at).map do |artifact|
        {
          id: artifact.id,
          stage: artifact.stage,
          artifact_kind: artifact.artifact_kind,
          content_type: artifact.content_type,
          checksum: artifact.checksum,
          size_bytes: artifact.size_bytes,
          redacted: artifact.redacted,
          redaction_metadata: artifact.redaction_metadata,
          created_at: artifact.created_at,
          content: read_artifact_content(artifact)
        }
      end
    }

    send_data(
      JSON.pretty_generate(payload),
      filename: "ingestion-run-#{@ingestion_run.id}-failure-bundle.json",
      type: "application/json"
    )
  end

  private

  def set_campaign
    @campaign = Campaign.find(params[:campaign_id])
  end

  def set_ingestion_run
    @ingestion_run = @campaign.ingestion_runs.find(params[:id])
  end

  def read_artifact_content(artifact)
    return nil unless artifact.artifact_file.attached?

    artifact.artifact_file.download
  end
end
