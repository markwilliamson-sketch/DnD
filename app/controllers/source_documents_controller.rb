class SourceDocumentsController < ApplicationController
  before_action :set_campaign
  before_action :set_source_document, only: [:retry_failed]

  def create
    uploaded_file = params.dig(:source_document, :document)
    if uploaded_file.blank?
      redirect_to campaign_path(@campaign), alert: "Select a PDF before uploading."
      return
    end

    source_document = @campaign.source_documents.new(status: "uploaded")
    source_document.document.attach(uploaded_file)
    source_document.filename = uploaded_file.original_filename
    source_document.save!

    ingestion_run = source_document.ingestion_runs.create!(
      campaign: @campaign,
      status: "queued",
      redaction_version: IngestionPipeline::StoragePolicy.redaction_version
    )
    Resque.enqueue(IngestPdfJob, source_document.id, ingestion_run.id)

    redirect_to campaign_path(@campaign), notice: "Document uploaded. Ingestion queued."
  rescue StandardError => error
    redirect_to campaign_path(@campaign), alert: "Upload failed: #{error.message}"
  end

  def retry_failed
    latest_run = @source_document.latest_ingestion_run
    unless latest_run&.failed?
      redirect_to campaign_path(@campaign), alert: "Only failed runs can be retried."
      return
    end

    ingestion_run = @source_document.ingestion_runs.create!(
      campaign: @campaign,
      status: "queued",
      redaction_version: IngestionPipeline::StoragePolicy.redaction_version
    )
    Resque.enqueue(IngestPdfJob, @source_document.id, ingestion_run.id)

    redirect_to campaign_path(@campaign), notice: "Retry queued for #{@source_document.filename}."
  end

  private

  def set_campaign
    @campaign = Campaign.find(params[:campaign_id])
  end

  def set_source_document
    @source_document = @campaign.source_documents.find(params[:id])
  end
end
