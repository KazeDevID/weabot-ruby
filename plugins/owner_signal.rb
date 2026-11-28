# frozen_string_literal: true

WeabotRuby.define_plugin "owner_signal" do
  category_tag "Owner"
  @owner_only = true

  on_commands "signal", "sighealth", "checksession", "repairsession" do |ctx|
    case ctx.command
    when "signal", "sighealth"
      health = ctx.socket.signal_health
      engine = health["engine"] || health[:engine] || "signal-wwr"
      healthy = health.key?("healthy") ? health["healthy"] : health[:healthy]
      stab = health["stabilizer"] || health[:stabilizer] || {}
      locks = health["locks"] || health[:locks] || {}
      ks = health["keyStore"] || health[:keyStore] || {}

      if stab.empty?
        next ctx.reply(
          "*Signal Status (#{engine})*\n" \
          "• Healthy: *#{healthy ? 'OK' : 'Offline'}*\n" \
          "• Mode: #{health['mode'] || ctx.config.transport_mode}\n" \
          "• Sesi Aktif: #{health['sessionsCount'] || 0}"
        )
      end

      ctx.reply(
        "*Signal Health (#{engine})*\n" \
        "• Status: *#{healthy ? 'Stabil' : 'Belum Aktif'}*\n" \
        "• Decrypt OK/Fail: #{stab['decryptSuccess'] || 0} / #{stab['decryptFailure'] || 0}\n" \
        "• Encrypt OK/Fail: #{stab['encryptSuccess'] || 0} / #{stab['encryptFailure'] || 0}\n" \
        "• Session Repaired: #{stab['sessionsRepaired'] || 0} | Migrated: #{stab['sessionsMigrated'] || 0}\n" \
        "• Active Locks: #{locks['activeLocks'] || 0} (Aliases: #{locks['registeredAliases'] || 0})\n" \
        "• KeyStore Hits/Corrupt Blocked: #{ks['hits'] || 0} / #{ks['corruptedFiltered'] || 0}"
      )
    when "checksession"
      target = ctx.args.first || ctx.jid
      res = ctx.socket.validate_session(target)
      exists = res["exists"] || res[:exists]
      reason = res["reason"] || res[:reason]
      via = res["viaAlias"] || res[:viaAlias]
      detail = exists ? "Aktif#{via ? " (via #{via})" : ''}" : "Tidak ada (#{reason || 'unknown'})"
      ctx.reply("*Status Sesi Signal*\n• Target: `#{WhatsappWebRuby::Utils::Jid.to_jid(target)}`\n• Sesi: *#{detail}*")
    when "repairsession"
      target = ctx.args.first || ctx.jid
      res = ctx.socket.repair_session(target)
      cleared = Array(res["clearedJids"] || res[:clearedJids])
      ctx.reply(
        "*Repair Sesi Signal*\n" \
        "• Status: *#{res['repaired'] || res[:repaired] ? 'Berhasil' : 'Selesai'}*\n" \
        "• Cleared: #{cleared.empty? ? target : cleared.join(', ')}"
      )
    end
  rescue StandardError => e
    ctx.reply("Signal command gagal: #{e.class} - #{e.message}")
  end
end
