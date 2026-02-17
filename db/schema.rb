# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2026_02_16_230503) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "campaigns", force: :cascade do |t|
    t.string "title", null: false
    t.text "notes"
    t.string "status", default: "draft", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "ingestion_artifacts", force: :cascade do |t|
    t.bigint "ingestion_run_id", null: false
    t.string "stage", null: false
    t.string "artifact_kind", null: false
    t.string "content_type", null: false
    t.string "checksum", null: false
    t.bigint "size_bytes", default: 0, null: false
    t.boolean "redacted", default: true, null: false
    t.bigint "file_blob_id"
    t.jsonb "redaction_metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["artifact_kind"], name: "index_ingestion_artifacts_on_artifact_kind"
    t.index ["created_at"], name: "index_ingestion_artifacts_on_created_at"
    t.index ["file_blob_id"], name: "index_ingestion_artifacts_on_file_blob_id"
    t.index ["ingestion_run_id"], name: "index_ingestion_artifacts_on_ingestion_run_id"
    t.index ["stage"], name: "index_ingestion_artifacts_on_stage"
  end

  create_table "ingestion_runs", force: :cascade do |t|
    t.bigint "campaign_id", null: false
    t.bigint "source_document_id", null: false
    t.string "status", default: "queued", null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.string "failure_stage"
    t.text "failure_reason"
    t.boolean "ocr_used", default: false, null: false
    t.integer "page_count"
    t.float "text_density_score"
    t.bigint "artifact_bytes_total", default: 0, null: false
    t.string "redaction_version", default: "v1", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id"], name: "index_ingestion_runs_on_campaign_id"
    t.index ["created_at"], name: "index_ingestion_runs_on_created_at"
    t.index ["source_document_id"], name: "index_ingestion_runs_on_source_document_id"
    t.index ["status"], name: "index_ingestion_runs_on_status"
  end

  create_table "source_documents", force: :cascade do |t|
    t.bigint "campaign_id", null: false
    t.string "filename", null: false
    t.boolean "text_extracted", default: false, null: false
    t.boolean "ocr_used", default: false, null: false
    t.integer "page_count"
    t.string "status", default: "uploaded", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id"], name: "index_source_documents_on_campaign_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ingestion_artifacts", "active_storage_blobs", column: "file_blob_id"
  add_foreign_key "ingestion_artifacts", "ingestion_runs"
  add_foreign_key "ingestion_runs", "campaigns"
  add_foreign_key "ingestion_runs", "source_documents"
  add_foreign_key "source_documents", "campaigns"
end
