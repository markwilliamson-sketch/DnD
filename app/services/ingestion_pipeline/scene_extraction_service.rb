module IngestionPipeline
  class SceneExtractionService
    MAX_SCENES = 40
    MAX_SCENES_PER_CHUNK = 3
    MAX_TITLE_LENGTH = 100
    MAX_SUMMARY_LENGTH = 280

    SCENE_SPLIT_PATTERNS = [
      /\A(?:location|encounter|situation)\s*:/i,
      /\A[A-Z]\d+\s*:\s+/,
      /\A(?:chapter|ch\.)\s*\d+\b/i
    ].freeze

    KEYWORD_KIND_MAP = {
      /(location|locations|rest|cave|caves|chamber|temple|observatory|shipwreck|harbor|isle|island|lair|sanctum|cloister|map)\b/i => "location",
      /(encounter|combat|battle|attack|ambush|zombie|monster|drake|harpy|fight|initiative)\b/i => "encounter",
      /(quest|overview|background|tip|running|ending|arrival|travel|exploring)\b/i => "situation"
    }.freeze

    def extract(chunks:)
      return { scenes: [] } if chunks.blank?

      scenes = chunks.flat_map do |chunk|
        extract_chunk_scenes(chunk).first(MAX_SCENES_PER_CHUNK)
      end

      { scenes: scenes.first(MAX_SCENES) }
    end

    private

    def extract_chunk_scenes(chunk)
      text = chunk.fetch(:text, "").to_s
      return [] if text.blank?

      lines = normalized_lines(text)
      return [] if lines.empty?

      explicit_sections = split_explicit_sections(lines)

      if explicit_sections.present?
        explicit_sections.filter_map do |section|
          build_scene(
            title: clean_title(section.first),
            section_text: section.join(" "),
            chunk: chunk
          )
        end
      else
        title = best_title(lines) || fallback_title(chunk)
        scene = build_scene(title: title, section_text: lines.join(" "), chunk: chunk)
        scene ? [scene] : []
      end
    end

    def split_explicit_sections(lines)
      markers = lines.each_index.select { |index| explicit_scene_heading?(lines[index]) }
      return [] if markers.empty?

      sections = []
      sections << lines[0...markers.first] if markers.first.positive?

      markers.each_with_index do |start_index, index|
        finish_index = (markers[index + 1] || lines.length) - 1
        section = lines[start_index..finish_index]
        sections << section if section.present?
      end

      sections
    end

    def explicit_scene_heading?(line)
      SCENE_SPLIT_PATTERNS.any? { |pattern| line.match?(pattern) }
    end

    def best_title(lines)
      heading = lines.find { |line| heading_candidate?(line) }
      clean_title(heading) if heading.present?
    end

    def heading_candidate?(line)
      return false if line.blank?
      return false if line.length > MAX_TITLE_LENGTH

      explicit_scene_heading?(line) ||
        line.match?(/\A[A-Z][A-Z0-9'&\- ]{3,}\z/) ||
        line.match?(/\A[A-Z][\w'\-]+(?:\s+[A-Z][\w'\-]+){1,6}\z/)
    end

    def build_scene(title:, section_text:, chunk:)
      summary = normalize_text(section_text)
      return nil if summary.blank?

      safe_title = title.presence || fallback_title(chunk)
      {
        title: safe_title,
        scene_kind: detect_kind("#{safe_title} #{summary}"),
        summary: summary[0, MAX_SUMMARY_LENGTH],
        page_start: chunk[:page_start],
        page_end: chunk[:page_end]
      }
    end

    def detect_kind(text)
      KEYWORD_KIND_MAP.each do |pattern, kind|
        return kind if text.match?(pattern)
      end
      "situation"
    end

    def clean_title(raw)
      return nil if raw.blank?

      text = normalize_text(raw)
      text = text.sub(/\A(?:location|encounter|situation)\s*:\s*/i, "")
      text = text[0, MAX_TITLE_LENGTH]
      text.presence
    end

    def fallback_title(chunk)
      "Scene page #{chunk[:page_start]}"
    end

    def normalized_lines(text)
      text.lines
        .map { |line| normalize_text(line) }
        .reject(&:blank?)
    end

    def normalize_text(text)
      text.to_s.gsub(/\s+/, " ").strip
    end
  end
end
