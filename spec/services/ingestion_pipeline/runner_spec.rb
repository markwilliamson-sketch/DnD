require "rails_helper"

RSpec.describe IngestionPipeline::Runner do
  FakePage = Struct.new(:text)
  FakeReader = Struct.new(:pages)

  let(:campaign) { Campaign.create!(title: "Diagnostics Campaign", status: "draft") }
  let(:source_document) do
    campaign.source_documents.create!(filename: "diagnostics.pdf", status: "uploaded").tap do |document|
      document.document.attach(
        io: StringIO.new("%PDF-1.4 fake"),
        filename: "diagnostics.pdf",
        content_type: "application/pdf"
      )
    end
  end
  let(:ingestion_run) do
    source_document.ingestion_runs.create!(
      campaign: campaign,
      status: "queued",
      redaction_version: "v1"
    )
  end

  it "captures failure artifacts for a simulated OCR failure" do
    low_density_reader = FakeReader.new([FakePage.new("x")])

    allow(PDF::Reader).to receive(:new).and_return(low_density_reader)
    runner = described_class.new(source_document: source_document, ingestion_run: ingestion_run)
    allow(runner).to receive(:perform_ocr_fallback).and_raise("OCR engine crashed")

    expect { runner.call }.to raise_error(RuntimeError, "OCR engine crashed")

    ingestion_run.reload
    expect(ingestion_run.status).to eq("failed")
    expect(ingestion_run.failure_stage).to eq("ocr")
    expect(ingestion_run.ingestion_artifacts.parser_error.exists?).to be(true)
  end

  it "stores request/response/validation artifacts for malformed scene output" do
    high_density_text = ("Location: Ravenloft Hall " * 40)
    reader = FakeReader.new([FakePage.new(high_density_text)])
    malformed_extractor = instance_double(IngestionPipeline::SceneExtractionService)

    allow(PDF::Reader).to receive(:new).and_return(reader)
    allow(malformed_extractor).to receive(:extract).and_return(
      { scenes: [{ title: nil, scene_kind: nil, summary: nil }] }
    )

    runner = described_class.new(source_document: source_document, ingestion_run: ingestion_run)
    runner.instance_variable_set(:@scene_extractor, malformed_extractor)

    expect { runner.call }.to raise_error(RuntimeError, "Malformed scene extraction response.")

    artifact_kinds = ingestion_run.reload.ingestion_artifacts.order(:created_at).pluck(:artifact_kind)
    expect(artifact_kinds).to include("llm_request", "llm_response", "validation_report", "parser_error")
  end
end
