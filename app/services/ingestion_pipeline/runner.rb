require "digest"
require "pdf/reader"
require "stringio"

module IngestionPipeline
  class Runner
    OCR_TEXT_DENSITY_THRESHOLD = 120.0
    CHUNK_SIZE_CHARS = 1_600

    def initialize(source_document:, ingestion_run:)
      @source_document = source_document
      @ingestion_run = ingestion_run
      @artifact_writer = ArtifactWriter.new(ingestion_run)
      @debug_logger = DebugLogger.new(ingestion_run)
      @scene_extractor = SceneExtractionService.new
      @current_stage = "upload"
      @last_successful_stage = nil
      @last_input_snapshot = {}
      @pdf_bytes = nil
    end

    def call
      debug_logger.log("run_started", filename: source_document.filename, status: ingestion_run.status)
      mark_running!

      pages = capture_upload_and_extract_pages
      pages = maybe_run_ocr(pages)
      chunk_map = build_chunk_map(pages)
      scenes = extract_scenes(chunk_map)
      prepared_prompts = capture_prompt_preparation(scenes)
      generate_images(prepared_prompts)

      source_document.update!(
        text_extracted: true,
        status: "ready",
        page_count: pages.size,
        ocr_used: ingestion_run.ocr_used
      )
      ingestion_run.update!(status: "succeeded", finished_at: Time.current)
      source_document.campaign.update!(status: "ready")
      debug_logger.log(
        "run_succeeded",
        pages: pages.size,
        ocr_used: ingestion_run.ocr_used,
        artifact_bytes_total: ingestion_run.reload.artifact_bytes_total
      )
    rescue StandardError => error
      capture_failure!(error)
      raise
    end

    private

    attr_reader :source_document, :ingestion_run, :artifact_writer, :debug_logger, :scene_extractor

    def mark_running!
      ingestion_run.update!(
        status: "running",
        started_at: Time.current,
        finished_at: nil,
        failure_stage: nil,
        failure_reason: nil,
        redaction_version: StoragePolicy.redaction_version
      )
      source_document.update!(status: "processing")
      source_document.campaign.update!(status: "processing")
      debug_logger.log("run_marked_running", stage: @current_stage)
    end

    def capture_upload_and_extract_pages
      @current_stage = "upload"
      debug_logger.log("stage_started", stage: @current_stage)
      @pdf_bytes = source_document.document.download
      upload_metadata = {
        filename: source_document.filename,
        mime_type: source_document.document.content_type,
        bytes: @pdf_bytes.bytesize,
        sha256: Digest::SHA256.hexdigest(@pdf_bytes)
      }
      write_artifact(stage: :upload, artifact_kind: :timing_report, payload: upload_metadata)
      @last_successful_stage = "upload"
      debug_logger.log("stage_completed", stage: "upload", bytes: upload_metadata[:bytes])

      @current_stage = "pdf_text_extract"
      debug_logger.log("stage_started", stage: @current_stage)
      started = monotonic_now
      reader = PDF::Reader.new(StringIO.new(@pdf_bytes))
      pages = reader.pages.map.with_index do |page, index|
        page_started = monotonic_now
        text = page.text.to_s
        payload = {
          page_number: index + 1,
          chars: text.length,
          elapsed_ms: elapsed_ms(page_started),
          text: text
        }
        write_artifact(stage: :pdf_text_extract, artifact_kind: :raw_text_page, payload: payload)
        debug_logger.log("page_extracted", page_number: index + 1, chars: text.length)
        text
      end
      raise "No pages were parsed from the uploaded PDF." if pages.empty?

      text_density = pages.join.length.to_f / pages.size
      extraction_stats = {
        page_count: pages.size,
        total_chars: pages.join.length,
        text_density_score: text_density,
        elapsed_ms: elapsed_ms(started)
      }
      write_artifact(stage: :pdf_text_extract, artifact_kind: :timing_report, payload: extraction_stats)
      ingestion_run.update!(page_count: pages.size, text_density_score: text_density)
      @last_input_snapshot = extraction_stats
      @last_successful_stage = "pdf_text_extract"
      debug_logger.log(
        "stage_completed",
        stage: "pdf_text_extract",
        page_count: pages.size,
        total_chars: extraction_stats[:total_chars],
        text_density_score: text_density.round(2)
      )
      pages
    end

    def maybe_run_ocr(pages)
      @current_stage = "ocr"
      debug_logger.log("stage_started", stage: @current_stage)
      score = ingestion_run.text_density_score.to_f
      needs_ocr = score < OCR_TEXT_DENSITY_THRESHOLD

      write_artifact(
        stage: :ocr,
        artifact_kind: :timing_report,
        payload: {
          text_density_score: score,
          threshold: OCR_TEXT_DENSITY_THRESHOLD,
          ocr_triggered: needs_ocr,
          reason: (needs_ocr ? "Text density below threshold." : "Text density above threshold.")
        }
      )

      unless needs_ocr
        @last_successful_stage = "ocr"
        debug_logger.log("stage_completed", stage: "ocr", ocr_triggered: false, text_density_score: score.round(2))
        return pages
      end

      ocr_result = perform_ocr_fallback(pages)
      processed_pages = ocr_result.fetch(:pages)
      ocr_metadata = ocr_result.fetch(:metadata, {})
      processed_pages = processed_pages.map.with_index do |text, index|
        payload = {
          page_number: index + 1,
          ocr_confidence: nil,
          text: text,
          note: "OCR processed with #{ocr_metadata[:engine] || 'unknown'}."
        }
        write_artifact(stage: :ocr, artifact_kind: :ocr_text_page, payload: payload)
        debug_logger.log("ocr_page_processed", page_number: index + 1, chars: text.length)
        text
      end.tap do
        ingestion_run.update!(ocr_used: true)
        debug_logger.log(
          "stage_completed",
          stage: "ocr",
          ocr_triggered: true,
          pages: processed_pages.length,
          metadata: ocr_metadata
        )
      end

      non_empty_page_count = processed_pages.count { |text| text.to_s.strip.present? }
      if non_empty_page_count.zero?
        write_artifact(
          stage: :ocr,
          artifact_kind: :validation_report,
          payload: {
            error: "No extractable text found after OCR fallback.",
            page_count: processed_pages.length,
            hint: "OCR engine ran but produced no text. Verify scan quality / OCR language settings."
          }
        )
        debug_logger.log(
          "ocr_empty_output",
          page_count: processed_pages.length,
          hint: "No text after OCR fallback; scene extraction cannot continue."
        )
        raise "No extractable text found after OCR fallback. Configure OCR before scene extraction."
      end

      processed_pages
    ensure
      @last_successful_stage = "ocr"
    end

    def build_chunk_map(pages)
      @current_stage = "chunking"
      debug_logger.log("stage_started", stage: @current_stage)
      chunks = []
      buffer = +""
      page_start = 1

      pages.each_with_index do |text, index|
        page_number = index + 1
        if (buffer.length + text.length) > CHUNK_SIZE_CHARS && buffer.present?
          chunks << chunk_payload(buffer, page_start, page_number - 1, chunks.length + 1)
          buffer = +""
          page_start = page_number
        end

        buffer << "\n" unless buffer.empty?
        buffer << text
      end

      chunks << chunk_payload(buffer, page_start, pages.length, chunks.length + 1) if buffer.present?

      write_artifact(
        stage: :chunking,
        artifact_kind: :timing_report,
        payload: { chunks: chunks, chunk_count: chunks.length }
      )
      @last_input_snapshot = chunks
      @last_successful_stage = "chunking"
      debug_logger.log(
        "stage_completed",
        stage: "chunking",
        chunk_count: chunks.length,
        chunk_preview: chunks.first(3).map { |chunk| chunk.slice(:chunk_index, :page_start, :page_end, :char_length, :token_estimate) }
      )
      chunks
    end

    def extract_scenes(chunk_map)
      @current_stage = "scene_extract"
      debug_logger.log("stage_started", stage: @current_stage, chunk_count: chunk_map.size)
      llm_request = {
        model: "dnd-scene-extractor-v1",
        schema: "scene_extraction_v1",
        chunk_count: chunk_map.size,
        chunks: chunk_map
      }
      write_artifact(stage: :scene_extract, artifact_kind: :llm_request, payload: llm_request)

      llm_response = scene_extractor.extract(chunks: chunk_map)
      write_artifact(stage: :scene_extract, artifact_kind: :llm_response, payload: llm_response)
      debug_logger.log(
        "scene_extract_response",
        scene_count: llm_response.fetch(:scenes, []).length,
        scene_preview: llm_response.fetch(:scenes, []).first(5)
      )
      validate_scene_response!(llm_response)
      @last_input_snapshot = llm_response
      @last_successful_stage = "scene_extract"
      debug_logger.log("stage_completed", stage: "scene_extract", scene_count: llm_response.fetch(:scenes).length)
      llm_response.fetch(:scenes)
    end

    def capture_prompt_preparation(scenes)
      @current_stage = "prompt_prepare"
      debug_logger.log("stage_started", stage: @current_stage, scenes: scenes.length)
      prepared = scenes.map do |scene|
        {
          title: scene.fetch(:title),
          scene_kind: scene.fetch(:scene_kind),
          summary: scene.fetch(:summary),
          image_prompt: "Illustrate #{scene.fetch(:title)} for a tabletop session, cinematic fantasy style.",
          audio_prompt: "Generate 3-5 minute ambient soundscape for #{scene.fetch(:title)}."
        }
      end
      write_artifact(
        stage: :prompt_prepare,
        artifact_kind: :validation_report,
        payload: { normalized_scene_payload: prepared, count: prepared.length }
      )
      @last_successful_stage = "prompt_prepare"
      debug_logger.log("stage_completed", stage: "prompt_prepare", prompt_count: prepared.length)
      prepared
    end

    def generate_images(prepared_prompts)
      @current_stage = "image_generate"
      debug_logger.log("stage_started", stage: @current_stage, prompts: prepared_prompts.length)

      unless Rails.configuration.x.openai.generate_images_during_ingestion
        write_artifact(
          stage: :image_generate,
          artifact_kind: :timing_report,
          payload: { skipped: true, reason: "INGEST_GENERATE_IMAGES is disabled." }
        )
        debug_logger.log("stage_completed", stage: "image_generate", generated_images: 0, skipped: true)
        @last_successful_stage = "image_generate"
        return
      end

      if Rails.configuration.x.openai.api_key.blank?
        write_artifact(
          stage: :image_generate,
          artifact_kind: :timing_report,
          payload: { skipped: true, reason: "OPENAI_API_KEY missing." }
        )
        debug_logger.log("stage_completed", stage: "image_generate", generated_images: 0, skipped: true)
        @last_successful_stage = "image_generate"
        return
      end

      generator = ImageGenerationService.new(
        api_key: Rails.configuration.x.openai.api_key,
        model: Rails.configuration.x.openai.image_model,
        size: Rails.configuration.x.openai.image_size,
        debug_logger: debug_logger
      )

      generated_count = 0
      prepared_prompts.each_with_index do |prompt_data, index|
        generation = generator.generate(prompt: prompt_data.fetch(:image_prompt))
        scene_title = prompt_data.fetch(:title)

        artifact = write_binary_artifact(
          stage: :image_generate,
          artifact_kind: :generated_image,
          filename: image_filename(index: index, scene_title: scene_title),
          bytes: generation.fetch(:image_bytes),
          content_type: "image/png",
          metadata: {
            scene_title: scene_title,
            scene_kind: prompt_data.fetch(:scene_kind),
            prompt: prompt_data.fetch(:image_prompt),
            revised_prompt: generation[:revised_prompt],
            model: generation[:model],
            size: generation[:size]
          }
        )

        generated_count += 1
        debug_logger.log(
          "image_generated",
          index: index + 1,
          scene_title: scene_title,
          artifact_id: artifact.id,
          bytes: artifact.size_bytes
        )
      rescue StandardError => e
        write_artifact(
          stage: :image_generate,
          artifact_kind: :parser_error,
          payload: {
            scene_title: prompt_data[:title],
            error_class: e.class.name,
            error_message: e.message
          }
        )
        debug_logger.log(
          "image_generation_error",
          scene_title: prompt_data[:title],
          error_class: e.class.name,
          error_message: e.message
        )
      end

      write_artifact(
        stage: :image_generate,
        artifact_kind: :timing_report,
        payload: {
          generated_images: generated_count,
          attempted_images: prepared_prompts.length,
          model: Rails.configuration.x.openai.image_model,
          size: Rails.configuration.x.openai.image_size
        }
      )
      @last_successful_stage = "image_generate"
      debug_logger.log(
        "stage_completed",
        stage: "image_generate",
        generated_images: generated_count,
        attempted_images: prepared_prompts.length
      )

      raise "Image generation failed for all scenes." if generated_count.zero? && prepared_prompts.present?
    end

    def validate_scene_response!(response)
      scenes = response.fetch(:scenes)
      raise "Scene extraction returned no scenes." if scenes.blank?

      invalid_scene = scenes.find do |scene|
        !scene.is_a?(Hash) || scene[:title].blank? || scene[:scene_kind].blank? || scene[:summary].blank?
      end

      return unless invalid_scene

      write_artifact(
        stage: :scene_extract,
        artifact_kind: :validation_report,
        payload: {
          error: "Malformed scene payload",
          invalid_scene: invalid_scene
        }
      )
      debug_logger.log("scene_validation_failed", invalid_scene: invalid_scene)
      raise "Malformed scene extraction response."
    end

    def capture_failure!(error)
      write_artifact(
        stage: @current_stage,
        artifact_kind: :parser_error,
        payload: {
          exception_class: error.class.name,
          message: error.message,
          backtrace: Array(error.backtrace).first(25),
          failing_stage: @current_stage,
          last_successful_stage: @last_successful_stage,
          input_snapshot: @last_input_snapshot
        }
      )
      debug_logger.log(
        "run_failed",
        failing_stage: @current_stage,
        last_successful_stage: @last_successful_stage,
        exception_class: error.class.name,
        message: error.message,
        input_snapshot: @last_input_snapshot
      )

      ingestion_run.update!(
        status: "failed",
        finished_at: Time.current,
        failure_stage: @current_stage,
        failure_reason: "#{error.class}: #{error.message}"
      )
      source_document.update!(status: "failed")
      source_document.campaign.update!(status: "failed")
    rescue StandardError => nested_error
      Rails.logger.error("Unable to capture ingestion failure artifact: #{nested_error.message}")
      debug_logger.log(
        "failure_capture_failed",
        original_error: "#{error.class}: #{error.message}",
        nested_error: "#{nested_error.class}: #{nested_error.message}"
      )
      ingestion_run.update!(
        status: "failed",
        finished_at: Time.current,
        failure_stage: @current_stage,
        failure_reason: "#{error.class}: #{error.message}"
      )
      source_document.update!(status: "failed")
      source_document.campaign.update!(status: "failed")
    end

    def chunk_payload(text, page_start, page_end, index)
      {
        chunk_index: index,
        page_start: page_start,
        page_end: page_end,
        char_length: text.length,
        token_estimate: (text.length / 4.0).ceil,
        text: text
      }
    end

    def write_artifact(stage:, artifact_kind:, payload:, content_type: nil)
      artifact = artifact_writer.write!(
        stage: stage,
        artifact_kind: artifact_kind,
        payload: payload,
        content_type: content_type
      )

      debug_logger.log(
        "artifact_written",
        stage: stage.to_s,
        artifact_kind: artifact_kind.to_s,
        artifact_id: artifact.id,
        bytes: artifact.size_bytes,
        redacted: artifact.redacted,
        redaction_markers: artifact.redaction_metadata["markers"]
      )
      artifact
    end

    def write_binary_artifact(stage:, artifact_kind:, filename:, bytes:, content_type:, metadata: {})
      artifact = artifact_writer.write_file!(
        stage: stage,
        artifact_kind: artifact_kind,
        filename: filename,
        bytes: bytes,
        content_type: content_type,
        metadata: metadata
      )

      debug_logger.log(
        "artifact_written",
        stage: stage.to_s,
        artifact_kind: artifact_kind.to_s,
        artifact_id: artifact.id,
        bytes: artifact.size_bytes,
        redacted: artifact.redacted,
        redaction_markers: artifact.redaction_metadata["markers"]
      )
      artifact
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def elapsed_ms(start_time)
      ((monotonic_now - start_time) * 1000.0).round(2)
    end

    def perform_ocr_fallback(pages)
      OcrService.new(
        pdf_bytes: @pdf_bytes,
        fallback_pages: pages,
        debug_logger: debug_logger
      ).call
    end

    def image_filename(index:, scene_title:)
      slug = scene_title.to_s.parameterize
      slug = "scene-#{index + 1}" if slug.blank?
      "#{index + 1}-#{slug}.png"
    end
  end
end
