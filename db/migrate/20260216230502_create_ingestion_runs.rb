class CreateIngestionRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :ingestion_runs do |t|
      t.references :campaign, null: false, foreign_key: true
      t.references :source_document, null: false, foreign_key: true
      t.string :status, null: false, default: "queued"
      t.datetime :started_at
      t.datetime :finished_at
      t.string :failure_stage
      t.text :failure_reason
      t.boolean :ocr_used, null: false, default: false
      t.integer :page_count
      t.float :text_density_score
      t.bigint :artifact_bytes_total, null: false, default: 0
      t.string :redaction_version, null: false, default: "v1"

      t.timestamps
    end

    add_index :ingestion_runs, :status
    add_index :ingestion_runs, :created_at
  end
end
