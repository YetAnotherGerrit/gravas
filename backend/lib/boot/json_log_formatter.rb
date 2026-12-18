require "json"
require "logger"
require "time"

module Gravas
  # Writes one JSON object per log line. Works with ActiveSupport::TaggedLogging:
  # tags such as the request id end up in "tags" instead of the message text.
  class JsonLogFormatter < ::Logger::Formatter
    def call(severity, time, progname, msg)
      tags = respond_to?(:current_tags) ? current_tags : []
      message = msg2str(msg)
      prefix = tags.map { |t| "[#{t}] " }.join
      message = message.delete_prefix(prefix) unless prefix.empty?

      entry = { time: time.utc.iso8601(3), level: severity, msg: message }
      entry[:progname] = progname if progname
      entry[:tags] = tags if tags.any?
      "#{JSON.generate(entry)}\n"
    end

    private

    def msg2str(msg)
      case msg
      when ::String then msg
      when ::Exception then "#{msg.message} (#{msg.class})\n#{(msg.backtrace || []).join("\n")}"
      else msg.inspect
      end
    end
  end
end
