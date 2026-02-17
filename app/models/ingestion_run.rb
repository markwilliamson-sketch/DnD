class IngestionRun < ApplicationRecord
  belongs_to :campaign
  belongs_to :source_document
  has_many :ingestion_artifacts, dependent: :destroy

  enum status: {
    queued: "queued",
    running: "running",
    succeeded: "succeeded",
    failed: "failed"
  }, _default: "queued"

  validates :redaction_version, presence: true

  scope :recent_first, -> { order(created_at: :desc) }

  def duration_seconds
    return nil if started_at.blank? || finished_at.blank?

    (finished_at - started_at).round(2)
  end

  def refresh_artifact_bytes!
    update_column(:artifact_bytes_total, ingestion_artifacts.sum(:size_bytes))
  end
end
