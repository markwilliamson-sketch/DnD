class CampaignsController < ApplicationController
  def index
    @campaigns = Campaign.order(created_at: :desc)
    @campaign = Campaign.new
  end

  def show
    @campaign = Campaign.find(params[:id])
    @source_documents = @campaign.source_documents.order(created_at: :desc)
    @ingestion_runs = @campaign.ingestion_runs.recent_first.includes(:source_document)
    @storage_usage_bytes = IngestionPipeline::StoragePruner.current_usage_bytes
    @show_storage_warning = IngestionPipeline::StoragePruner.warning_threshold_reached?
  end

  def create
    @campaign = Campaign.new(campaign_params)

    if @campaign.save
      redirect_to campaign_path(@campaign), notice: "Campaign created."
    else
      @campaigns = Campaign.order(created_at: :desc)
      render :index, status: :unprocessable_entity
    end
  end

  private

  def campaign_params
    params.require(:campaign).permit(:title, :notes)
  end
end
