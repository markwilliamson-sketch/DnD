class Campaign < ApplicationRecord
  has_many :source_documents, dependent: :destroy
  has_many :ingestion_runs, dependent: :destroy

  enum status: {
    draft: "draft",
    processing: "processing",
    ready: "ready",
    failed: "failed"
  }, _default: "draft"

  validates :title, presence: true
end
