require "rails_helper"

RSpec.describe IngestionPipeline::StoragePruner do
  let(:campaign) { Campaign.create!(title: "Prune Campaign", status: "draft") }
  let(:source_document) { campaign.source_documents.create!(filename: "prune.pdf", status: "uploaded") }

  before do
    IngestionArtifact.delete_all
    IngestionRun.delete_all
  end

  it "prunes oldest runs first when over cap" do
    old_run = IngestionRun.create!(campaign:, source_document:, status: "succeeded", redaction_version: "v1", created_at: 2.days.ago)
    new_run = IngestionRun.create!(campaign:, source_document:, status: "succeeded", redaction_version: "v1", created_at: 1.day.ago)

    IngestionArtifact.create!(
      ingestion_run: old_run,
      stage: "upload",
      artifact_kind: "timing_report",
      content_type: "application/json",
      checksum: "old",
      size_bytes: 3_000,
      redacted: true
    )
    IngestionArtifact.create!(
      ingestion_run: new_run,
      stage: "upload",
      artifact_kind: "timing_report",
      content_type: "application/json",
      checksum: "new",
      size_bytes: 3_000,
      redacted: true
    )

    allow(IngestionPipeline::StoragePolicy).to receive(:max_bytes).and_return(5_000)
    described_class.new(preserve_run_id: new_run.id).ensure_capacity!(incoming_bytes: 500)

    expect(IngestionRun.find_by(id: old_run.id)).to be_nil
    expect(IngestionRun.find_by(id: new_run.id)).to be_present
  end

  it "partially prunes within preserved oversized run by priority" do
    run = IngestionRun.create!(campaign:, source_document:, status: "failed", redaction_version: "v1")

    low_priority = IngestionArtifact.create!(
      ingestion_run: run,
      stage: "pdf_text_extract",
      artifact_kind: "raw_text_page",
      content_type: "application/json",
      checksum: "raw",
      size_bytes: 3_000,
      redacted: true
    )
    high_priority = IngestionArtifact.create!(
      ingestion_run: run,
      stage: "scene_extract",
      artifact_kind: "parser_error",
      content_type: "application/json",
      checksum: "err",
      size_bytes: 3_000,
      redacted: true
    )

    allow(IngestionPipeline::StoragePolicy).to receive(:max_bytes).and_return(4_500)
    described_class.new(preserve_run_id: run.id).ensure_capacity!(incoming_bytes: 1)

    expect(IngestionArtifact.find_by(id: low_priority.id)).to be_nil
    expect(IngestionArtifact.find_by(id: high_priority.id)).to be_present
  end
end
