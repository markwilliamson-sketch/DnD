class IngestionArtifact < ApplicationRecord
  belongs_to :ingestion_run
  has_one_attached :artifact_file

  enum stage: {
    upload: "upload",
    pdf_text_extract: "pdf_text_extract",
    ocr: "ocr",
    chunking: "chunking",
    scene_extract: "scene_extract",
    prompt_prepare: "prompt_prepare",
    image_generate: "image_generate"
  }

  enum artifact_kind: {
    raw_text_page: "raw_text_page",
    ocr_text_page: "ocr_text_page",
    llm_request: "llm_request",
    llm_response: "llm_response",
    generated_image: "generated_image",
    parser_error: "parser_error",
    validation_report: "validation_report",
    timing_report: "timing_report"
  }

  validates :checksum, :content_type, :size_bytes, :stage, :artifact_kind, presence: true
  validates :redacted, inclusion: { in: [true, false] }

  after_commit :refresh_run_bytes

  private

  def refresh_run_bytes
    IngestionRun.find_by(id: ingestion_run_id)&.refresh_artifact_bytes!
  end
end
