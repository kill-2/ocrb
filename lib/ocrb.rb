# frozen_string_literal: true

require_relative "ocrb/version"

require 'base64'
require 'json'
require 'net/http'
require 'open3'
require 'securerandom'
require 'tmpdir'
require 'uri'

module Ocrb
  module Extractors
    class OllamaCli
      def extract(image_path, prompt)
        result, = Open3.capture2('ollama', 'run', 'glm-ocr:bf16', "Given image #{image_path}. #{prompt}")
        result
      end
    end

    class Auge
      def extract(image_path, prompt)
        result, = Open3.capture2('auge', '--ocr', '--langs', prompt, image_path)
        result
      end
    end

    class OpenAi
      def initialize(
        # url: 'http://localhost:11434/v1',
        # model: 'glm-ocr:bf16',
        url: 'http://127.0.0.1:1234/v1',
        model: 'zai-org/glm-4.6v-flash',
        api_key: 'asdf',
        json: false
      )
        @uri = URI(File.join(url, 'chat/completions'))
        @api_key = api_key
        @model = model
        @json = json
      end

      def extract(image_path, prompt)
        req_body = {
          model: @model,
          messages: [
            {
              role: 'user',
              content: [
                { type: 'text', text: prompt },
                { type: 'image_url', image_url: { url: image_data_url(image_path) } }
              ]
            }
          ]
        }
        req_body.merge!(response_format)

        request = Net::HTTP::Post.new(@uri)
        request['Authorization'] = "Bearer #{@api_key}"
        request['Content-Type'] = 'application/json'
        request.body = JSON.generate(req_body)

        response = Net::HTTP.start(@uri.host, @uri.port, use_ssl: false) do |http|
          http.request(request)
        end
        payload = JSON.parse(response.body)

        unless response.is_a?(Net::HTTPSuccess)
          message = response.body
          raise "OpenAI OCR failed: #{message}"
        end

        payload.dig('choices', 0, 'message', 'content').to_s
      end

      private

      def response_format
        case @json
        when true
          {response_format: {type: 'json_object'}}
        when Hash
          {
            response_format: {
              type: 'json_schema',
              json_schema: {
                name: "whatever",
                schema: {strict: true}.merge(@json)
              }
            }
          }
        else
          {}
        end
      end

      def image_data_url(image_path)
        encoded = Base64.strict_encode64(File.binread(image_path))
        "data:#{mime_type(image_path)};base64,#{encoded}"
      end

      def mime_type(image_path)
        case File.extname(image_path).downcase
        when '.jpg', '.jpeg'
          'image/jpeg'
        when '.png'
          'image/png'
        else
          'application/octet-stream'
        end
      end
    end
  end

  module Resizers
    class Noop
      def resize(image_path)
        image_path
      end
    end

    class Sips
      def initialize(resample_width: 512)
        @resample_width = resample_width.to_s
      end

      def resize(image_path)
        tmp_path = File.join(Dir.tmpdir, "#{SecureRandom.uuid_v7}#{File.extname(image_path)}")
        system('sips', '--resampleWidth', @resample_width, image_path, '--out', tmp_path, out: File::NULL, err: File::NULL)
        tmp_path
      end
    end
  end

  class << self
    def run(image_path, prompt, resizer: nil, extractor: nil)
      image_path = (resizer || Resizers::Noop.new).resize(image_path)
      (extractor || Extractors::OllamaCli.new).extract(image_path, prompt)
    end
  end
end
