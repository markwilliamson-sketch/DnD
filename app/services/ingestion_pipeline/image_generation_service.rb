require "base64"
require "json"
require "net/http"
require "uri"

module IngestionPipeline
  class ImageGenerationService
    class GenerationError < StandardError; end

    OPENAI_IMAGES_GENERATIONS_PATH = "/v1/images/generations".freeze
    OPENAI_IMAGES_LEGACY_PATH = "/v1/images".freeze

    def initialize(api_key:, model:, size:, debug_logger: nil)
      @api_key = api_key
      @model = model
      @size = size
      @debug_logger = debug_logger
    end

    def generate(prompt:)
      raise GenerationError, "OPENAI_API_KEY is missing." if api_key.blank?

      response, response_body = request_image(
        path: OPENAI_IMAGES_GENERATIONS_PATH,
        prompt: prompt
      )

      if response.code.to_i == 404
        debug_logger&.log(
          "image_api_retry",
          reason: "404 on /v1/images/generations, retrying legacy /v1/images",
          model: model
        )
        response, response_body = request_image(
          path: OPENAI_IMAGES_LEGACY_PATH,
          prompt: prompt
        )
      end

      unless response.is_a?(Net::HTTPSuccess)
        message = response_body.dig("error", "message") || response.message
        raise GenerationError, "OpenAI image request failed (#{response.code}): #{message}"
      end

      data = Array(response_body["data"]).first
      b64_image = data&.dig("b64_json")
      raise GenerationError, "OpenAI response missing b64_json image data." if b64_image.blank?

      {
        image_bytes: Base64.decode64(b64_image),
        revised_prompt: data["revised_prompt"],
        model: model,
        size: size
      }
    rescue JSON::ParserError => e
      raise GenerationError, "Failed to parse OpenAI image response: #{e.message}"
    end

    private

    attr_reader :api_key, :model, :size, :debug_logger

    def request_image(path:, prompt:)
      uri = URI.parse("https://api.openai.com#{path}")
      request = Net::HTTP::Post.new(uri)
      request["Authorization"] = "Bearer #{api_key}"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(
        model: model,
        prompt: prompt,
        size: size,
        response_format: "b64_json"
      )

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
        http.request(request)
      end
      response_body = parse_json(response.body)

      debug_logger&.log(
        "image_api_response",
        path: path,
        status: response.code.to_i,
        model: model,
        size: size,
        body_preview: response_body
      )

      [response, response_body]
    end

    def parse_json(body)
      JSON.parse(body.to_s)
    rescue JSON::ParserError
      { "raw_body" => body.to_s[0, 1_200] }
    end
  end
end
