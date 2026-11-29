# frozen_string_literal: true

require "whatsapp-web-ruby"

module WeabotRuby
  # Non-global immutable/encapsulated bot configuration.
  class Config
    attr_accessor :bot_name, :prefix, :owners, :owner_lids, :allow_from_me, :transport_mode,
                  :auth_folder, :pairing_number, :pairing_code, :print_qr,
                  :per_jid_interval, :max_retry_attempts,
                  :api_enabled, :api_host, :api_port, :api_key,
                  :webhook_url, :webhook_secret,
                  :phone_number_id, :access_token, :db_path, :plugins_dir
    attr_reader :mode

    def initialize(overrides = {})
      load_dotenv!

      @bot_name = env_or("BOT_NAME", "Weabot Ruby", overrides[:bot_name])
      @prefix = env_or("BOT_PREFIX", "!", overrides[:prefix])
      @mode = normalize_mode(env_or("BOT_MODE", "public", overrides[:mode]))
      @owners = parse_owners(overrides[:owners] || ENV.fetch("OWNER_NUMBERS", "6281234567890"))
      @owner_lids = parse_lids(overrides[:owner_lids] || ENV.fetch("OWNER_LIDS", ""))
      @allow_from_me = overrides.key?(:allow_from_me) ? overrides[:allow_from_me] : ENV.fetch("ALLOW_FROM_ME", "true") == "true"

      @transport_mode = env_or("TRANSPORT_MODE", "bridge", overrides[:transport_mode]).to_sym
      @auth_folder = env_or("AUTH_FOLDER", "./auth_info", overrides[:auth_folder])
      @pairing_number = env_or("PAIRING_NUMBER", "", overrides[:pairing_number])
      raw_pairing_code = overrides[:pairing_code] || overrides[:custom_pairing_code] ||
                         ENV["PAIRING_CODE"] || ENV["CUSTOM_PAIRING_CODE"] || ENV["WHATSAPP_PAIRING_CODE"]
      @pairing_code = WhatsappWebRuby::Utils::Jid.normalize_pairing_code(raw_pairing_code).to_s
      @print_qr = overrides.key?(:print_qr) ? overrides[:print_qr] : ENV.fetch("PRINT_QR", "true") == "true"

      @per_jid_interval = (overrides[:per_jid_interval] || ENV.fetch("PER_JID_INTERVAL", "1.2")).to_f
      @max_retry_attempts = (overrides[:max_retry_attempts] || ENV.fetch("MAX_RETRY_ATTEMPTS", "3")).to_i

      @api_enabled = overrides.key?(:api_enabled) ? overrides[:api_enabled] : ENV.fetch("API_ENABLED", "true") == "true"
      @api_host = env_or("API_HOST", "0.0.0.0", overrides[:api_host])
      @api_port = (overrides[:api_port] || ENV.fetch("API_PORT", "4567")).to_i
      @api_key = env_or("API_KEY", "", overrides[:api_key])
      @webhook_url = env_or("WEBHOOK_URL", "", overrides[:webhook_url])
      @webhook_secret = env_or("WEBHOOK_SECRET", "", overrides[:webhook_secret])

      @phone_number_id = env_or("WHATSAPP_PHONE_NUMBER_ID", "", overrides[:phone_number_id])
      @access_token = env_or("WHATSAPP_ACCESS_TOKEN", "", overrides[:access_token])

      @db_path = overrides[:db_path] || File.expand_path("../data/database.json", __dir__)
      @plugins_dir = overrides[:plugins_dir] || File.expand_path("../plugins", __dir__)
    end

    def pairing_code=(value)
      @pairing_code = WhatsappWebRuby::Utils::Jid.normalize_pairing_code(value).to_s
    end
    alias custom_pairing_code pairing_code
    alias custom_pairing_code= pairing_code=

    def mode=(value)
      @mode = normalize_mode(value)
    end

    def self_mode?
      @mode == :self
    end

    def public_mode?
      @mode == :public
    end

    def owner?(jid_or_phone)
      return false if jid_or_phone.nil? || jid_or_phone.to_s.empty?

      normalized = WhatsappWebRuby::Utils::Jid.jid_normalized_user(jid_or_phone.to_s)
      return true if @owner_lids.include?(normalized)

      clean = WhatsappWebRuby.sanitize_whatsapp_number(normalized)
      !clean.empty? && @owners.include?(clean)
    end

    def register_owner_jid(jid_or_phone)
      return if jid_or_phone.nil? || jid_or_phone.to_s.empty?

      normalized = WhatsappWebRuby::Utils::Jid.jid_normalized_user(jid_or_phone.to_s)
      if WhatsappWebRuby::Utils::Jid.lid_jid?(normalized)
        @owner_lids << normalized unless @owner_lids.include?(normalized)
      else
        clean = WhatsappWebRuby.sanitize_whatsapp_number(normalized)
        @owners << clean unless clean.empty? || @owners.include?(clean)
      end
    end

    private

    def normalize_mode(val)
      val.to_s.strip.downcase == "self" ? :self : :public
    end

    def env_or(key, default, override)
      return override unless override.nil?

      val = ENV[key]
      (val.nil? || val.empty?) ? default : val
    end

    def parse_owners(raw)
      list = raw.is_a?(Array) ? raw : raw.to_s.split(",")
      list.map do |item|
        normalized = WhatsappWebRuby::Utils::Jid.jid_normalized_user(item.to_s.strip)
        WhatsappWebRuby.sanitize_whatsapp_number(normalized)
      end.reject(&:empty?).uniq
    end

    def parse_lids(raw)
      list = raw.is_a?(Array) ? raw : raw.to_s.split(",")
      list.map { |item| WhatsappWebRuby::Utils::Jid.jid_normalized_user(item.to_s.strip) }
          .reject(&:empty?)
          .uniq
    end

    def load_dotenv!
      env_file = File.expand_path("../.env", __dir__)
      return unless File.exist?(env_file)

      File.readlines(env_file, encoding: "UTF-8").each do |line|
        trimmed = line.strip
        next if trimmed.empty? || trimmed.start_with?("#")

        key, val = trimmed.split("=", 2)
        next unless key && val

        clean_val = val.strip.sub(/\A(["'])(.*)\1\z/, '\2')
        ENV[key.strip] ||= clean_val
      end
    end
  end
end
