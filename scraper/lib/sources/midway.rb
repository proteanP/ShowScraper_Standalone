require 'open-uri'
require 'nokogiri'
require 'json'

class Midway
  # themidwaysf.com is behind a Cloudflare bot challenge, so read the venue's
  # JamBase page instead: it lists the same shows as schema.org JSON-LD.
  MAIN_URL = "https://www.jambase.com/venue/the-midway"
  EVENT_TYPES = %w[Event MusicEvent].freeze
  TITLE_SUFFIX = / - San Francisco - The Midway - \w{3} \d{1,2}, \d{4}\z/

  cattr_accessor :events_limit
  self.events_limit = 200

  def self.run(events_limit: self.events_limit, &foreach_event_blk)
    events = []
    get_events.each do |event|
      break if events.count >= events_limit
      events.push(parse_event_data(event, &foreach_event_blk))
    end
    events
  end

  class << self
    private

    def get_events
      doc = Nokogiri::HTML(URI.open(MAIN_URL, "User-Agent" => "Mozilla/5.0").read)
      doc.css('script[type="application/ld+json"]').flat_map do |script|
        Array.wrap(JSON.parse(script.text)).select { |data| data.is_a?(Hash) && EVENT_TYPES.include?(data["@type"]) }
      rescue JSON::ParserError
        []
      end
    end

    def parse_event_data(event, &foreach_event_blk)
      {
        date: DateTime.parse(event["startDate"]),
        img: Array(event["image"]).first.to_s,
        title: event["name"].to_s.sub(TITLE_SUFFIX, ""),
        url: event["url"],
        details: ""
      }.
        tap { |data| Utils.print_event_preview(self, data) }.
        tap { |data| foreach_event_blk&.call(data) }
    end
  end
end
