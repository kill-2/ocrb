# frozen_string_literal: true

require "test_helper"

class TestOcrb < Minitest::Test
  def test_that_it_has_a_version_number
    refute_nil ::Ocrb::VERSION
  end

  def test_run_uses_the_public_ocrb_namespace
    resizer = Class.new do
      attr_reader :seen_path

      def resize(image_path)
        @seen_path = image_path
        "resized.png"
      end
    end.new

    extractor = Class.new do
      attr_reader :seen_path, :seen_prompt

      def extract(image_path, prompt)
        @seen_path = image_path
        @seen_prompt = prompt
        "recognized text"
      end
    end.new

    result = Ocrb.run("original.png", "read this", resizer: resizer, extractor: extractor)

    assert_equal "recognized text", result
    assert_equal "original.png", resizer.seen_path
    assert_equal "resized.png", extractor.seen_path
    assert_equal "read this", extractor.seen_prompt
  end
end
