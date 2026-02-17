require "rails_helper"

RSpec.describe "Ingestion runs", type: :system do
  before do
    driven_by(:rack_test)
  end

  it "shows diagnostics for a failed run" do
    campaign = Campaign.create!(title: "System Campaign", status: "draft")
    document = campaign.source_documents.create!(filename: "system.pdf", status: "failed")
    run = document.ingestion_runs.create!(
      campaign: campaign,
      status: "failed",
      redaction_version: "v1",
      failure_stage: "scene_extract",
      failure_reason: "schema mismatch",
      artifact_bytes_total: 2048
    )

    visit campaign_ingestion_run_path(campaign, run)

    expect(page).to have_content("Ingestion Run ##{run.id}")
    expect(page).to have_content("scene_extract")
    expect(page).to have_content("schema mismatch")
    expect(page).to have_content("Download Redacted Failure Bundle")
  end
end
