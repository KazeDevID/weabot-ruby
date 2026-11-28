# frozen_string_literal: true

require "open3"
require "pp"

WeabotRuby.define_plugin "owner_eval" do
  category_tag "Owner"
  @owner_only = true

  format_output = lambda do |text, limit: 3500|
    str = text.to_s
    return str if str.length <= limit

    "#{str[0, limit]}\n... (terpotong, total #{str.length} karakter)"
  end

  run_ruby_eval = lambda do |ctx, code|
    trimmed = code.to_s.strip
    if trimmed.empty?
      next ctx.reply("Masukkan kode Ruby untuk dievaluasi. Contoh: `#{ctx.config.prefix}eval 1 + 1` atau `> 1 + 1`")
    end

    begin
      result = eval(trimmed, ctx.eval_binding, "(eval)", 1)
      formatted = if result.is_a?(String)
                    result.inspect
                  else
                    PP.pp(result, +"").strip
                  end
      ctx.reply(format_output.call(formatted))
    rescue ScriptError, StandardError => e
      loc = e.backtrace&.first(2)&.join("\n")
      msg = "#{e.class}: #{e.message}"
      msg = "#{msg}\n#{loc}" if loc && !loc.empty?
      ctx.reply(format_output.call(msg))
    end
  end

  run_shell_exec = lambda do |ctx, command|
    trimmed = command.to_s.strip
    if trimmed.empty?
      next ctx.reply("Masukkan perintah shell. Contoh: `#{ctx.config.prefix}exec uname -a` atau `$ ls`")
    end

    begin
      output, status = Open3.capture2e(trimmed)
      cleaned = output.to_s.strip
      if cleaned.empty?
        msg = status.success? ? "Done" : "Done (exit #{status.exitstatus})"
        ctx.reply(msg)
      else
        prefix_note = status.success? ? "" : "[exit #{status.exitstatus}]\n"
        ctx.reply(format_output.call("#{prefix_note}#{cleaned}"))
      end
    rescue StandardError => e
      ctx.reply("#{e.class}: #{e.message}")
    end
  end

  on_commands "eval", "ev", "exec", "sh" do |ctx|
    case ctx.command
    when "eval", "ev"
      run_ruby_eval.call(ctx, ctx.text)
    when "exec", "sh"
      run_shell_exec.call(ctx, ctx.text)
    end
  end

  on_no_prefix(/\A(?:=>|>|\$)\s*\S/, silent_non_owner: true) do |ctx|
    raw = ctx.text.to_s.strip
    if raw.start_with?("=>")
      code = raw[2..].to_s.strip
      run_ruby_eval.call(ctx, code) unless code.empty?
    elsif raw.start_with?(">")
      code = raw[1..].to_s.strip
      run_ruby_eval.call(ctx, code) unless code.empty?
    elsif raw.start_with?("$")
      cmd = raw[1..].to_s.strip
      run_shell_exec.call(ctx, cmd) unless cmd.empty?
    end
  end
end
