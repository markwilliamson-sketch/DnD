require "open3"
require "tmpdir"

module IngestionPipeline
  class OcrService
    EngineUnavailable = Class.new(StandardError)
    CommandFailed = Class.new(StandardError)

    DEFAULT_DPI = 200

    def initialize(pdf_bytes:, fallback_pages:, debug_logger: nil)
      @pdf_bytes = pdf_bytes
      @fallback_pages = fallback_pages
      @debug_logger = debug_logger
    end

    def call
      ensure_dependencies!

      Dir.mktmpdir("ingestion-ocr") do |dir|
        pdf_path = File.join(dir, "document.pdf")
        File.binwrite(pdf_path, pdf_bytes)

        render_pdf_pages!(pdf_path, dir)
        image_paths = rendered_image_paths(dir)
        raise CommandFailed, "pdftoppm produced no page images for OCR." if image_paths.empty?

        pages = image_paths.each_with_index.map do |image_path, index|
          text = run_tesseract!(image_path)
          text = fallback_pages[index].to_s if text.to_s.strip.empty?
          text
        end

        {
          pages: pages,
          metadata: {
            engine: "tesseract",
            dpi: dpi,
            language: language,
            rendered_pages: image_paths.length,
            empty_pages_after_ocr: pages.count { |text| text.to_s.strip.empty? }
          }
        }
      end
    end

    private

    attr_reader :pdf_bytes, :fallback_pages, :debug_logger

    def ensure_dependencies!
      missing = []
      missing << "pdftoppm" unless command_available?("pdftoppm")
      missing << "tesseract" unless command_available?("tesseract")
      return if missing.empty?

      raise EngineUnavailable,
            "Missing OCR dependencies: #{missing.join(', ')}. Install poppler and tesseract."
    end

    def command_available?(command)
      _stdout, _stderr, status = Open3.capture3("which", command)
      status.success?
    end

    def render_pdf_pages!(pdf_path, output_dir)
      run_command!(
        "pdftoppm",
        [
          "pdftoppm",
          "-r", dpi.to_s,
          "-png",
          pdf_path,
          File.join(output_dir, "page")
        ]
      )
    end

    def rendered_image_paths(output_dir)
      Dir.glob(File.join(output_dir, "page-*.png")).sort_by do |path|
        path[/page-(\d+)\.png$/, 1].to_i
      end
    end

    def run_tesseract!(image_path)
      stdout, = run_command!(
        "tesseract",
        [
          "tesseract",
          image_path,
          "stdout",
          "-l", language,
          "--dpi", dpi.to_s
        ]
      )

      stdout.to_s
    end

    def run_command!(name, args)
      stdout, stderr, status = Open3.capture3(*args)
      debug_logger&.log(
        "ocr_command",
        command: name,
        args: args,
        status: status.exitstatus,
        stdout: stdout.to_s,
        stderr: stderr.to_s
      )

      return [stdout, stderr] if status.success?

      raise CommandFailed, "#{name} failed (exit #{status.exitstatus}): #{stderr.presence || stdout}"
    end

    def dpi
      ENV.fetch("OCR_DPI", DEFAULT_DPI).to_i
    end

    def language
      ENV.fetch("OCR_LANGUAGE", "eng")
    end
  end
end
