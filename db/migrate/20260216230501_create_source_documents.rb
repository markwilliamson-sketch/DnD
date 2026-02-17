class CreateSourceDocuments < ActiveRecord::Migration[7.1]
  def change
    create_table :source_documents do |t|
      t.references :campaign, null: false, foreign_key: true
      t.string :filename, null: false
      t.boolean :text_extracted, null: false, default: false
      t.boolean :ocr_used, null: false, default: false
      t.integer :page_count
      t.string :status, null: false, default: "uploaded"

      t.timestamps
    end
  end
end
