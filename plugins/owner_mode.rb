# frozen_string_literal: true

WeabotRuby.define_plugin "owner_mode" do
  category_tag "Owner"
  @owner_only = true

  apply_mode = lambda do |ctx, new_mode|
    previous = ctx.config.mode
    ctx.config.mode = new_mode
    ctx.db.set_setting("bot_mode", new_mode.to_s)

    desc = if new_mode == :self
             "Hanya Owner & self-chat yang dapat menjalankan perintah bot."
           else
             "Semua pengguna dapat menjalankan perintah bot."
           end

    if previous == new_mode
      ctx.reply("Mode bot sudah aktif di *#{new_mode.to_s.upcase}*.\n#{desc}")
    else
      ctx.reply("Mode bot diubah dari *#{previous.to_s.upcase}* ke *#{new_mode.to_s.upcase}* dan disimpan.\n#{desc}")
    end
  end

  on_commands "self", "public", "mode", "botmode" do |ctx|
    case ctx.command
    when "self"
      apply_mode.call(ctx, :self)
    when "public"
      apply_mode.call(ctx, :public)
    when "mode", "botmode"
      arg = ctx.args.first.to_s.downcase
      case arg
      when "self"
        apply_mode.call(ctx, :self)
      when "public"
        apply_mode.call(ctx, :public)
      when "toggle"
        target = ctx.config.self_mode? ? :public : :self
        apply_mode.call(ctx, target)
      when ""
        current = ctx.config.mode.to_s.upcase
        body = <<~TEXT.strip
          *Pengaturan Mode Bot*
          • Mode Aktif: *#{current}*
          • Self-Chat (fromMe): *#{ctx.config.allow_from_me ? 'Aktif' : 'Nonaktif'}*
          • Jumlah Owner: *#{ctx.config.owners.size}*

          Gunakan `#{ctx.config.prefix}self`, `#{ctx.config.prefix}public`, atau `#{ctx.config.prefix}mode toggle`:
        TEXT

        ctx.button_builder
           .set_title(ctx.config.bot_name)
           .set_subtitle("Mode: #{current}")
           .set_body(body)
           .add_reply("Mode SELF", "owner_mode_self")
           .add_reply("Mode PUBLIC", "owner_mode_public")
           .send(ctx.jid)
      else
        ctx.reply("Argumen tidak dikenal: `#{arg}`. Gunakan `#{ctx.config.prefix}mode [self|public|toggle]`, `#{ctx.config.prefix}self`, atau `#{ctx.config.prefix}public`.")
      end
    end
  end

  on_buttons "owner_mode_*" do |ctx|
    case ctx.button_id
    when "owner_mode_self"
      apply_mode.call(ctx, :self)
    when "owner_mode_public"
      apply_mode.call(ctx, :public)
    end
  end
end
