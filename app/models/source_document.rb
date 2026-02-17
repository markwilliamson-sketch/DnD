class SourceDocument < ApplicationRecord
  belongs_to :campaign
  has_many :ingestion_runs, dependent: :destroy

  has_one_attached :document

  enum status: {
    uploaded: "uploaded",
    processing: "processing",
    ready: "ready",
    failed: "failed"
  }, _default: "uploaded"

  validates :filename, presence: true

  before_validation :sync_filename_from_attachment

  def latest_ingestion_run
    ingestion_runs.order(created_at: :desc).first
  end

  private

  def sync_filename_from_attachment
    return unless document.attached?

    self.filename = document.filename.to_s
  end
end
