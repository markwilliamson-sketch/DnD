require "rails_helper"

RSpec.describe "Ingestion failure bundle", type: :request do
  it "returns run metadata and artifact content as JSON" do
    campaign = Campaign.create!(title: "Bundle Campaign", status: "draft")
    document = campaign.source_documents.create!(filename: "bundle.pdf", status: "failed")
    run = document.ingestion_runs.create!(
      campaign: campaign,
      status: "failed",
      redaction_version: "v1",
      failure_stage: "scene_extract",
      failure_reason: "malformed response"
    )
    artifact = run.ingestion_artifacts.create!(
      stage: "scene_extract",
      artifact_kind: "parser_error",
      content_type: "application/json",
      checksum: "abc",
      size_bytes: 64,
      redacted: true,
      redaction_metadata: { markers: { email: 1 } }
    )
    artifact.artifact_file.attach(
      io: StringIO.new('{"error":"failed"}'),
      filename: "artifact.json",
      content_type: "application/json"
    )

    get download_failure_bundle_campaign_ingestion_run_path(campaign, run)

    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)
    expect(body.dig("ingestion_run", "id")).to eq(run.id)
    expect(body.dig("ingestion_run", "status")).to eq("failed")
    expect(body.fetch("artifacts").length).to eq(1)
    expect(body.fetch("artifacts").first.fetch("artifact_kind")).to eq("parser_error")
  end
end
