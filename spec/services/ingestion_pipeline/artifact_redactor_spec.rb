require "rails_helper"

RSpec.describe IngestionPipeline::ArtifactRedactor do
  it "redacts email phone and credential-like values" do
    input = <<~TEXT
      Contact dm@example.com or 555-123-4567
      token=sk-abcdefghijklmnopqrstuvwxyz123456
      api_key: AKIA1234567890ABCDEF
    TEXT

    result = described_class.new.call(input)

    expect(result.content).to include("[REDACTED_EMAIL]")
    expect(result.content).to include("[REDACTED_PHONE]")
    expect(result.content).to include("[REDACTED_SECRET]")
    expect(result.redacted).to be(true)
    expect(result.markers.values.sum).to be >= 3
  end
end
