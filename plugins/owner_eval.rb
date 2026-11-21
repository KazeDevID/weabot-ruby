require 'open3'

def handle_no_prefix_plugin(text, is_owner, &reply)
  return false unless is_owner && text

  if text.start_with?('>')
    code = text[1..].to_s.strip
    return false if code.empty?
    begin
      result = eval(code)
      reply.call(result.inspect)
    rescue StandardError => e
      reply.call("#{e.class}: #{e.message}")
    end
    return true
  end

  if text.start_with?('$')
    command = text[1..].to_s.strip
    return false if command.empty?
    stdout, stderr, _status = Open3.capture3(command)
    output = stdout.empty? ? stderr : stdout
    reply.call(output.empty? ? 'Done' : output)
    return true
  end

  false
end
