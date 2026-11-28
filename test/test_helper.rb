# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
$LOAD_PATH.unshift File.expand_path("../../ruby-gem/lib", __dir__)
$LOAD_PATH.unshift File.expand_path("../../whatsapp-web-ruby/lib", __dir__)

require "minitest/autorun"
require "bot"
