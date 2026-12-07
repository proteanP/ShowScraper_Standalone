class Yoshis
  # Fairly shitty calendar. There is no way to join the dates up with the event info
  # (e.g. calendar metadata and event data are stored in separate lists in the DOM
  # and only look like they're related via positioning).
  #
  # Furthermore, the event details page combines multiple events into one
  # (e.g. a string of dates for a single artist) which makes thing difficult.
  #
  # However if the window is resized to mobile-view, the CSS is more semantic
  # and we can parse minimal info (e.g. no details) from the calendar view directly.
  MAIN_URL = "https://yoshis.com/events/calendar"

  cattr_accessor :months_limit, :events_limit
  self.months_limit = 3
  self.events_limit = 200

  def self.run(events_limit: self.events_limit, &foreach_event_blk)
    results = []
    $driver.get(MAIN_URL)
    months_limit.times do |i|
      events = get_events
      events.each do |event|
        next if results.count >= events_limit
        result = parse_event_data(event, &foreach_event_blk)
        results.push(*result)
      end
      break if results.count >= events_limit
      got_next_page = get_next_page unless i == months_limit - 1
      break unless got_next_page
    end
    results.compact
  end

  class << self
    private

    def get_events
      # resize the window so we get the better-organized mobile view
      max_width, max_height = $driver.execute_script("return [window.screen.availWidth, window.screen.availHeight];")
      $driver.manage.window.resize_to(500, max_height)

      # scroll down so all the data is loaded
      $driver.execute_script("window.scrollBy(0,document.body.scrollHeight)")

      # close pesky popup
      $driver.css(".fancybox-button--close")[0]&.click
      sleep 1

      $driver.css(".event-indv")
    end

    def get_next_page
      btn = $driver.css(".fc-button-next")[0]
      return if !btn || btn.attribute("unselectable") == "on"
      btn.click
      true
    rescue => e
      ENV["DEBUGGER"] == "true" ? binding.pry : raise
    end

    def parse_event_data(event, &foreach_event_blk)
      return unless event.css(".eimage a")[0]
      dates = parse_date(event) rescue return
      dates.map do |date|
        {
          url: event.css(".eimage a")[0].attribute("href"),
          img: event.css(".eimage img")[0].attribute("src"),
          date: date,
          title: parse_title(event),
          details: ""
        }.
        tap { |data| Utils.print_event_preview(self, data) }.
        tap { |data| foreach_event_blk&.call(data) }
      end
    rescue => e
      ENV["DEBUGGER"] == "true" ? binding.pry : raise
    end

    def parse_title(event)
      title_node = event.css(".etitle h3 a")[0] || event.css(".etitle")[0]
      subtitle_node = event.css(".etitle .topline")[0]
      title = title_node&.text(strip: true)
      subtitle = subtitle_node&.text(strip: true)
      [subtitle, title].compact.reject(&:empty?).join(" - ")
    end

    def parse_date(event)
      date_str = event.css(".edate")[0].text.tr("\t\n", " ")
      parse_date_range(date_str.strip)
      # month, day = date_str.split("\n")[0].scan(/(\d+)\.(\d+)/)[0]
      # DateTime.parse("#{month}/#{day}")
    end
    require 'date'

    def parse_date_range(date_range_str)
      if !date_range_str.include?(' to ')
        date = date_range_str.match(/\d+\.\d+/)[0]
        month, day = date.split('.').map(&:to_i)
        return [resolve_date(month, day)]
      end

      # Splitting the string to extract the start and end dates
      start_str, end_str = date_range_str.split(' to ').map(&:strip).map do |str|
        str.match(/\d+\.\d+/)[0]
      end
    
      # Extracting the month and day from the date strings
      start_month, start_day = start_str.split('.').map(&:to_i)
      end_month, end_day = end_str.split('.').map(&:to_i)
    
      start_date = resolve_date(start_month, start_day)
      # Handling year change if the end month is earlier in the year than the start month
      end_year = end_month < start_month ? start_date.year + 1 : start_date.year
      end_date = Date.new(end_year, end_month, end_day)

      # Generating the range of dates
      (start_date..end_date).to_a
    end

    # The calendar only shows month.day and starts at the current month,
    # so months earlier than the current one belong to next year.
    def resolve_date(month, day)
      year = Date.today.year
      year += 1 if month < Date.today.month
      Date.new(year, month, day)
    end
  end
end
