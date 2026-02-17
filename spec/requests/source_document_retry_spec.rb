require "rails_helper"

RSpec.describe "Source document retry", type: :request do
  it "creates a new queued run for failed ingestion" do
    campaign = Campaign.create!(title: "Retry Campaign", status: "draft")
    document = campaign.source_documents.create!(filename: "retry.pdf", status: "failed")
    document.ingestion_runs.create!(
      campaign: campaign,
      status: "failed",
      redaction_version: "v1",
      failure_stage: "ocr",
      failure_reason: "simulated"
    )

    allow(Resque).to receive(:enqueue).and_return(true)
    post retry_failed_campaign_source_document_path(campaign, document)

    expect(response).to redirect_to(campaign_path(campaign))
    expect(document.ingestion_runs.order(:created_at).last.status).to eq("queued")
  end
end
