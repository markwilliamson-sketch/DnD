require "digest"
require "stringio"

module IngestionPipeline
  class ArtifactWriter
    def initialize(ingestion_run)
      @ingestion_run = ingestion_run
      @redactor = ArtifactRedactor.new
    end

    def write!(stage:, artifact_kind:, payload:, content_type: nil)
      raw_content, resolved_content_type = serialize_payload(payload, content_type)
      redaction_result = @redactor.call(raw_content)
      bytes = redaction_result.content.bytesize

      StoragePruner.new(preserve_run_id: ingestion_run.id).ensure_capacity!(incoming_bytes: bytes)

      artifact = ingestion_run.ingestion_artifacts.create!(
        stage: stage.to_s,
        artifact_kind: artifact_kind.to_s,
        content_type: resolved_content_type,
        checksum: Digest::SHA256.hexdigest(redaction_result.content),
        size_bytes: bytes,
        redacted: redaction_result.redacted,
        redaction_metadata: {
          markers: redaction_result.markers,
          redaction_version: StoragePolicy.redaction_version
        }
      )

      artifact.artifact_file.attach(
        io: StringIO.new(redaction_result.content),
        filename: artifact_filename(stage, artifact_kind, resolved_content_type),
        content_type: resolved_content_type
      )
      artifact.update_column(:file_blob_id, artifact.artifact_file.blob_id)
      ingestion_run.refresh_artifact_bytes!
      artifact
    end

    def write_file!(stage:, artifact_kind:, filename:, bytes:, content_type:, metadata: {})
      content = bytes.is_a?(String) ? bytes.b : bytes.to_s.b
      size_bytes = content.bytesize

      StoragePruner.new(preserve_run_id: ingestion_run.id).ensure_capacity!(incoming_bytes: size_bytes)

      artifact = ingestion_run.ingestion_artifacts.create!(
        stage: stage.to_s,
        artifact_kind: artifact_kind.to_s,
        content_type: content_type,
        checksum: Digest::SHA256.hexdigest(content),
        size_bytes: size_bytes,
        redacted: false,
        redaction_metadata: {
          markers: {},
          redaction_version: StoragePolicy.redaction_version,
          metadata: metadata
        }
      )

      artifact.artifact_file.attach(
        io: StringIO.new(content),
        filename: filename,
        content_type: content_type
      )
      artifact.update_column(:file_blob_id, artifact.artifact_file.blob_id)
      ingestion_run.refresh_artifact_bytes!
      artifact
    end

    private

    attr_reader :ingestion_run

    def serialize_payload(payload, content_type)
      return [payload, content_type || "text/plain"] if payload.is_a?(String)

      [JSON.pretty_generate(payload), content_type || "application/json"]
    rescue JSON::GeneratorError
      [payload.to_s, content_type || "text/plain"]
    end

    def artifact_filename(stage, artifact_kind, content_type)
      extension = content_type == "application/json" ? "json" : "txt"
      "artifact-#{stage}-#{artifact_kind}-#{Time.current.to_i}.#{extension}"
    end
  end
end
