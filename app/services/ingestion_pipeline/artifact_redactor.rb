module IngestionPipeline
  class ArtifactRedactor
    Result = Struct.new(:content, :markers, :redacted, keyword_init: true)

    EMAIL_PATTERN = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i
    PHONE_PATTERN = /\b(?:\+?1[-.\s]?)?\(?\d{3}\)?[-.\s]?\d{3}[-.\s]?\d{4}\b/
    OPENAI_KEY_PATTERN = /\bsk-[A-Za-z0-9]{20,}\b/
    AWS_KEY_PATTERN = /\bAKIA[0-9A-Z]{16}\b/
    SECRET_PAIR_PATTERN = /(\b(?:api[_-]?key|token|secret|password)\b\s*[:=]\s*["']?)([^"',\s]+)/i

    def call(raw_content)
      content = normalize(raw_content)
      markers = Hash.new(0)

      content = redact_pattern(content, :email, EMAIL_PATTERN, markers, "[REDACTED_EMAIL]")
      content = redact_pattern(content, :phone, PHONE_PATTERN, markers, "[REDACTED_PHONE]")
      content = redact_pattern(content, :openai_key, OPENAI_KEY_PATTERN, markers, "[REDACTED_OPENAI_KEY]")
      content = redact_pattern(content, :aws_access_key, AWS_KEY_PATTERN, markers, "[REDACTED_AWS_ACCESS_KEY]")
      content = redact_secret_pairs(content, markers)

      Result.new(content:, markers: markers.to_h, redacted: markers.values.sum.positive?)
    end

    private

    def normalize(raw_content)
      return raw_content if raw_content.is_a?(String)

      JSON.pretty_generate(raw_content)
    rescue JSON::GeneratorError
      raw_content.to_s
    end

    def redact_pattern(content, key, pattern, markers, replacement)
      content.gsub(pattern) do |match|
        markers[key] += 1
        replacement
      end
    end

    def redact_secret_pairs(content, markers)
      content.gsub(SECRET_PAIR_PATTERN) do
        markers[:credential_pair] += 1
        "#{Regexp.last_match(1)}[REDACTED_SECRET]"
      end
    end
  end
end
