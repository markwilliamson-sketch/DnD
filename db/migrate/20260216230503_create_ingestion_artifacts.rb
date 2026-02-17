class CreateIngestionArtifacts < ActiveRecord::Migration[7.1]
  def change
    create_table :ingestion_artifacts do |t|
      t.references :ingestion_run, null: false, foreign_key: true
      t.string :stage, null: false
      t.string :artifact_kind, null: false
      t.string :content_type, null: false
      t.string :checksum, null: false
      t.bigint :size_bytes, null: false, default: 0
      t.boolean :redacted, null: false, default: true
      t.bigint :file_blob_id
      t.jsonb :redaction_metadata, null: false, default: {}

      t.timestamps
    end

    add_index :ingestion_artifacts, :stage
    add_index :ingestion_artifacts, :artifact_kind
    add_index :ingestion_artifacts, :created_at
    add_index :ingestion_artifacts, :file_blob_id
    add_foreign_key :ingestion_artifacts, :active_storage_blobs, column: :file_blob_id
  end
end
