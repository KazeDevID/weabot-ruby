# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "test_helper"

class BotPluginsTest < Minitest::Test
  def setup
    @tmp_dir = File.join(Dir.tmpdir, "weabot_ruby_test_#{Process.pid}_#{rand(10_000)}")
    FileUtils.mkdir_p(@tmp_dir)

    @config = WeabotRuby::Config.new(
      bot_name: "TestBot",
      prefix: "!",
      owners: ["628111111111"],
      transport_mode: :memory,
      api_enabled: false,
      per_jid_interval: 0.01,
      db_path: File.join(@tmp_dir, "db.json")
    )

    @bot = WeabotRuby::Bot.new(@config)
    @bot.dispatcher.start
    @bot.socket.connect
  end

  def teardown
    @bot&.stop
    FileUtils.rm_rf(@tmp_dir) if @tmp_dir
  end

  def emit_text(from:, text:, id: "M_#{rand(10_000)}", push_name: "Tester", participant: nil, from_me: false)
    key = { "remoteJid" => from, "id" => id, "fromMe" => from_me }
    key["participant"] = participant if participant

    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        {
          "key" => key,
          "pushName" => push_name,
          "message" => { "conversation" => text }
        }
      ]
    )
  end

  def emit_button(from:, button_id:, id: "B_#{rand(10_000)}", from_me: false)
    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        {
          "key" => { "remoteJid" => from, "id" => id, "fromMe" => from_me },
          "pushName" => "Tester",
          "message" => {
            "buttonsResponseMessage" => {
              "selectedButtonId" => button_id,
              "selectedDisplayText" => button_id
            }
          }
        }
      ]
    )
  end

  def sent_messages
    @bot.socket.adapter.sent_messages
  end

  def test_menu_ping_calc_and_interactive_demos
    emit_text(from: "628222222222@s.whatsapp.net", text: "!menu")
    emit_text(from: "628222222222@s.whatsapp.net", text: "!ping")
    emit_text(from: "628222222222@s.whatsapp.net", text: "!calc (100 * 3) + 45")
    emit_text(from: "628222222222@s.whatsapp.net", text: "!carousel")
    emit_text(from: "628222222222@s.whatsapp.net", text: "!flow")
    emit_text(from: "628222222222@s.whatsapp.net", text: "!rich")
    emit_button(from: "628222222222@s.whatsapp.net", button_id: "menu_demo_button")

    assert_equal 7, sent_messages.size
    assert_equal "Hasil: *345*", sent_messages[2][:content][:text]
    assert sent_messages[3][:content].dig(:viewOnceMessage, :message, :interactiveMessage, :carouselMessage)
    assert sent_messages[5][:content].dig(:botForwardedMessage, :message, :richResponseMessage)
  end

  def test_owner_guard_self_mode_and_broadcast_queue
    # Non-owner cannot trigger owner-only broadcast
    emit_text(from: "628222222222@s.whatsapp.net", text: "!broadcast Hello")
    assert_includes sent_messages.last[:content][:text], "hanya tersedia untuk Owner"

    # Seed another user via normal message
    emit_text(from: "628333333333@s.whatsapp.net", text: "!ping")
    before = sent_messages.size

    # Owner triggers broadcast via rate-limited Dispatcher
    emit_text(from: "628111111111@s.whatsapp.net", text: "!broadcast Update sistem")
    @bot.dispatcher.wait_until_empty(timeout: 5)
    assert_equal before + 3, sent_messages.size # 1 confirmation + 2 target users

    # Owner switches to self mode; non-owner messages are ignored
    emit_text(from: "628111111111@s.whatsapp.net", text: "!self")
    count_after_self = sent_messages.size
    emit_text(from: "628222222222@s.whatsapp.net", text: "!ping")
    assert_equal count_after_self, sent_messages.size

    # Owner can hot-reload plugins
    emit_text(from: "628111111111@s.whatsapp.net", text: "!reload")
    assert_includes sent_messages.last[:content][:text], "me-reload"
  end

  def test_group_only_guard
    emit_text(from: "628222222222@s.whatsapp.net", text: "!groupinfo")
    assert_includes sent_messages.last[:content][:text], "di dalam Grup"

    emit_text(
      from: "120363000123@g.us",
      participant: "628222222222@s.whatsapp.net",
      text: "!groupinfo"
    )
    assert_includes sent_messages.last[:content][:text], "Mock Group"
  end

  def test_from_me_self_commands_anti_loop_and_lid_owner
    # Non-command from_me message must be ignored
    before = sent_messages.size
    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        { "key" => { "remoteJid" => "628222222222@s.whatsapp.net", "id" => "SELF_CHAT_1", "fromMe" => true },
          "message" => { "conversation" => "halo apa kabar" } }
      ]
    )
    assert_equal before, sent_messages.size

    # Command sent from own paired phone works
    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        { "key" => { "remoteJid" => "628222222222@s.whatsapp.net", "id" => "SELF_CMD_1", "fromMe" => true },
          "message" => { "conversation" => "!ping" } }
      ]
    )
    assert_equal before + 1, sent_messages.size
    assert_includes sent_messages.last[:content][:text], "Pong!"

    # Message ID generated by bot itself must not re-trigger even if it starts with prefix
    bot_msg_id = sent_messages.last[:id]
    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        { "key" => { "remoteJid" => "628222222222@s.whatsapp.net", "id" => bot_msg_id, "fromMe" => true },
          "message" => { "conversation" => "!ping" } }
      ]
    )
    assert_equal before + 1, sent_messages.size

    # History sync 'append' messages must be ignored
    @bot.handle_messages_upsert(
      "type" => "append",
      "messages" => [
        { "key" => { "remoteJid" => "628222222222@s.whatsapp.net", "id" => "HIST_1", "fromMe" => false },
          "message" => { "conversation" => "!ping" } }
      ]
    )
    assert_equal before + 1, sent_messages.size

    # Owner with @lid remoteJid + remoteJidAlt phone JID passes owner guard
    @bot.handle_messages_upsert(
      "type" => "notify",
      "messages" => [
        { "key" => { "remoteJid" => "998877665544@lid", "remoteJidAlt" => "628111111111@s.whatsapp.net", "id" => "LID_1", "fromMe" => false },
          "message" => { "conversation" => "!reload" } }
      ]
    )
    assert_includes sent_messages.last[:content][:text], "me-reload"
  end

  def test_owner_eval_and_shell_commands
    # No-prefix Ruby eval (>) and (=>) with access to ctx & bot
    emit_text(from: "628111111111@s.whatsapp.net", text: "> 1 + 2")
    assert_equal "3", sent_messages.last[:content][:text]

    emit_text(from: "628111111111@s.whatsapp.net", text: "=> ctx.config.bot_name")
    assert_equal "\"TestBot\"", sent_messages.last[:content][:text]

    # SyntaxError in eval must be rescued cleanly without crashing
    emit_text(from: "628111111111@s.whatsapp.net", text: "> 1 +")
    assert_includes sent_messages.last[:content][:text], "SyntaxError"

    # Prefixed !eval works for owner
    emit_text(from: "628111111111@s.whatsapp.net", text: "!eval 6 * 7")
    assert_equal "42", sent_messages.last[:content][:text]

    # Self-chat (from_me: true) supports no-prefix eval
    emit_text(from: "628222222222@s.whatsapp.net", text: "> 10 + 5", from_me: true)
    assert_equal "15", sent_messages.last[:content][:text]

    # Non-owner !eval gets owner-only notice, while non-owner > / $ is silently ignored
    emit_text(from: "628222222222@s.whatsapp.net", text: "!eval 1 + 1")
    assert_includes sent_messages.last[:content][:text], "hanya tersedia untuk Owner"

    before_non_owner = sent_messages.size
    emit_text(from: "628222222222@s.whatsapp.net", text: "> 1 + 1")
    emit_text(from: "628222222222@s.whatsapp.net", text: "$ echo nope")
    assert_equal before_non_owner, sent_messages.size

    # Shell execution ($) and (!exec) for owner
    emit_text(from: "628111111111@s.whatsapp.net", text: "$ echo weabot_ok")
    assert_equal "weabot_ok", sent_messages.last[:content][:text]

    emit_text(from: "628111111111@s.whatsapp.net", text: "!exec echo exec_ok")
    assert_equal "exec_ok", sent_messages.last[:content][:text]
  end

  def test_self_public_mode_controls_and_persistence
    # Device-suffixed owner JID must match owner?
    assert @bot.config.owner?("628111111111:12@s.whatsapp.net")

    # Public mode allows non-owner
    assert @bot.config.public_mode?
    emit_text(from: "628222222222@s.whatsapp.net", text: "!ping")
    assert_includes sent_messages.last[:content][:text], "Pong!"

    # Switch to SELF mode
    emit_text(from: "628111111111@s.whatsapp.net", text: "!self")
    assert @bot.config.self_mode?
    assert_equal "self", @bot.db.setting("bot_mode")
    assert_includes sent_messages.last[:content][:text], "SELF"

    # Non-owner ignored in SELF mode, owner still works
    count = sent_messages.size
    emit_text(from: "628222222222@s.whatsapp.net", text: "!ping")
    assert_equal count, sent_messages.size

    emit_text(from: "628111111111@s.whatsapp.net", text: "> 2 + 2")
    assert_equal "4", sent_messages.last[:content][:text]

    # Switch back to PUBLIC mode
    emit_text(from: "628111111111@s.whatsapp.net", text: "!public")
    assert @bot.config.public_mode?
    assert_equal "public", @bot.db.setting("bot_mode")

    emit_text(from: "628222222222@s.whatsapp.net", text: "!ping")
    assert_includes sent_messages.last[:content][:text], "Pong!"

    # !mode interactive menu, button toggle, and !mode toggle
    emit_text(from: "628111111111@s.whatsapp.net", text: "!mode")
    assert sent_messages.last[:content].dig(:viewOnceMessage, :message, :interactiveMessage)

    emit_button(from: "628111111111@s.whatsapp.net", button_id: "owner_mode_self")
    assert @bot.config.self_mode?

    emit_text(from: "628111111111@s.whatsapp.net", text: "!mode toggle")
    assert @bot.config.public_mode?

    # Persisted mode survives Bot restart
    emit_text(from: "628111111111@s.whatsapp.net", text: "!mode self")
    restarted_bot = WeabotRuby::Bot.new(
      WeabotRuby::Config.new(
        bot_name: "TestBot",
        prefix: "!",
        owners: ["628111111111"],
        transport_mode: :memory,
        api_enabled: false,
        db_path: @config.db_path
      )
    )
    assert restarted_bot.config.self_mode?
  ensure
    restarted_bot&.stop
  end

  def test_signal_wwr_and_proto_builder_plugins
    # Non-owner blocked from owner_signal commands
    emit_text(from: "628222222222@s.whatsapp.net", text: "!signal")
    assert_includes sent_messages.last[:content][:text], "hanya tersedia untuk Owner"

    # Owner checks signal health, session validation, and repair
    emit_text(from: "628111111111@s.whatsapp.net", text: "!signal")
    assert_includes sent_messages.last[:content][:text], "signal-wwr"

    emit_text(from: "628111111111@s.whatsapp.net", text: "!checksession 628222222222")
    assert_includes sent_messages.last[:content][:text], "628222222222@s.whatsapp.net"

    emit_text(from: "628111111111@s.whatsapp.net", text: "!repairsession 628222222222")
    assert_includes sent_messages.last[:content][:text], "Berhasil"

    # ProtoBuilder plugins (!poll & !proto)
    emit_text(from: "628222222222@s.whatsapp.net", text: "!poll")
    assert sent_messages.last[:content].dig(:pollCreationMessageV3)

    emit_text(from: "628222222222@s.whatsapp.net", text: "!proto Halo dari proto")
    ext = sent_messages.last[:content][:extendedTextMessage]
    assert_equal "Halo dari proto", ext[:text]
    assert_includes ext.dig(:contextInfo, :mentionedJid), "628222222222@s.whatsapp.net"

    # ctx.proto_builder works inside > eval
    emit_text(from: "628111111111@s.whatsapp.net", text: "> ctx.proto_builder.extended_text('eval-proto').build[:extendedTextMessage][:text]")
    assert_equal '"eval-proto"', sent_messages.last[:content][:text]
  end

  def test_custom_pairing_code_config_and_bot_request
    assert_raises(WhatsappWebRuby::ValidationError) do
      WeabotRuby::Config.new(pairing_code: "BAD")
    end
    assert_raises(WhatsappWebRuby::ValidationError) do
      WeabotRuby::Config.new(pairing_code: "KAZE2026")
    end

    custom_cfg = WeabotRuby::Config.new(
      bot_name: "PairingBot",
      pairing_number: "081234567890",
      pairing_code: "kaze-2126",
      transport_mode: :memory,
      api_enabled: false,
      db_path: File.join(@tmp_dir, "pairing_db.json")
    )
    assert_equal "KAZE2126", custom_cfg.pairing_code

    pairing_bot = WeabotRuby::Bot.new(custom_cfg)
    pairing_bot.socket.connect
    thread = pairing_bot.request_pairing!(custom_cfg.pairing_number)
    thread.join
    assert_equal "KAZE2126", pairing_bot.socket.pairing_code
  ensure
    pairing_bot&.stop
  end
end
