# app/services/wikidata/parsers/date_to_rism.rb
# Convert Wikidata birth/death time strings into a RISM 100$d string.
#
# Public API:
#   h = Wikidata::Parsers::DateToRism.get_dates(person_item_json)
#   # => { date_b: "+1616-00-00T00:00:00Z", date_d: "+1676-00-00T00:00:00Z" } or nil
#
#   Wikidata::Parsers::DateToRism.wikidata2rism(h)
#   # => "1616-1676" or nil

module Wikidata
  module Parsers
    module DateToRism
      include Base
      module_function

      PID_DATE_OF_BIRTH = "P569"
      PID_DATE_OF_DEATH = "P570"

      QID_GREGORIAN = "Q1985727"
      QID_JULIAN = "Q1985786"

      WIKIDATA_TIME_PRECISIONS = {
        0 => :billion_years,
        1 => :hundred_million_years,
        2 => :ten_million_years,
        3 => :million_years,
        4 => :hundred_thousand_years,
        5 => :ten_thousand_years,
        6 => :millennium,
        7 => :century,
        8 => :decade,
        9 => :year,
        10 => :month,
        11 => :day,
        12 => :hour,
        13 => :minute,
        14 => :second
      }.freeze

      def extract_qid(input)
        input.to_s[/Q\d+/]
      end

      # Extract raw Wikidata time strings for birth/death.
      #
      # Returns:
      #   { date_b: "+YYYY-..T..Z", date_d: "+YYYY-..T..Z" }
      # If one side is missing, that key is nil.
      # Returns nil only if BOTH are missing/unavailable.
      def get_dates(item_json)
        b = best_time_statement(item_json, PID_DATE_OF_BIRTH)
        d = best_time_statement(item_json, PID_DATE_OF_DEATH)

        date_b, type_b, precision_b = time_string_from_statement(b)
        date_d, type_d, precision_d = time_string_from_statement(d)

        return nil if date_b.nil? && date_d.nil?
        {
          date_b: date_b, 
          date_d: date_d, 
          type_b: type_b,
          type_d: type_d,
          precision_b: precision_b,
          precision_d: precision_d
        }
      end

      # Convert {date_b:, date_d:} to a RISM 100$d life-date string.
      #
      # Rules implemented (current):
      # - Exact year => "1879"
      # - Unknown month/day does not make a known year approximate.
      # - Missing death => "*" suffix
      # - Missing birth => "+" suffix
      #
      # Returns nil if input nil or both dates missing.
      def wikidata2rism(date_hash)
        return nil unless date_hash.is_a?(Hash)

        date_b = date_hash[:date_b] || date_hash["date_b"]
        date_d = date_hash[:date_d] || date_hash["date_d"]

        return nil if date_b.nil? && date_d.nil?

        b_tok = token_from_time_string(date_b)
        d_tok = token_from_time_string(date_d)

        extra = calendar_suffix(date_hash)

        return nil if b_tok.nil? && d_tok.nil?
        return "#{b_tok}*#{extra}" if b_tok && d_tok.nil?
        return "#{d_tok}+#{extra}" if d_tok && b_tok.nil?

        "#{b_tok}-#{d_tok}#{extra}"
      end

      # ---- internals ----

      # A preferred unknown/no-value statement must not hide another statement
      # containing a usable date. Still ignore deprecated dates and prefer valid
      # preferred statements over normal ones.
      def best_time_statement(item_json, pid)
        statements = Base.statements(item_json, pid).select do |statement|
          next false unless statement.is_a?(Hash) && statement["rank"] != "deprecated"

          time = Base.value_content_hash(statement)&.dig("time")
          time.is_a?(String) && parse_time_ymd(time).first
        end
        statements.find { |statement| statement["rank"] == "preferred" } || statements.first
      end

      # Wikidata represents unknown components as zero. Format the available
      # components directly: Date.iso8601 cannot parse a year-only Wikidata date.
      # Precision also prevents placeholder month/day values from being shown.
      def format_time_string(time_str, precision = nil)
        return unless time_str.is_a?(String)

        year, month, day = parse_time_ymd(time_str)
        return unless year

        precision = precision.nil? ? (day ? 11 : month ? 10 : 9) : precision.to_i
        return year.to_s if precision <= 9 || month.nil?
        return format("%02d.%s", month, year) if precision == 10 || day.nil?

        format("%02d.%02d.%s", day, month, year)
      end

      def life_date_note(date_hash)
        return unless date_hash.is_a?(Hash)

        dates = %w[b d].filter_map do |side|
          time = date_hash["date_#{side}".to_sym] || date_hash["date_#{side}"]
          precision = date_hash["precision_#{side}".to_sym] || date_hash["precision_#{side}"]
          format_time_string(time, precision)
        end
        return if dates.empty?

        dates.join("-") + calendar_suffix(date_hash)
      end

      def calendar_suffix(date_hash)
        calendars = %w[b d].map { |side| (date_hash["type_#{side}".to_sym] || date_hash["type_#{side}"]).to_s }
        calendars = calendars.reject(&:blank?).uniq
        calendars.empty? ? "" : " (#{calendars.join(', ')})"
      end

      # Extracts "+YYYY-..T..Z" from a P569/P570 statement if present, else nil.
      def time_string_from_statement(statement)
        content = Base.value_content_hash(statement)
        return nil unless content.is_a?(Hash)

        calendar_qid = extract_qid(content["calendarmodel"])
        calendar = :unknown
        calendar = "" if calendar_qid == QID_GREGORIAN
        calendar = :julian if calendar_qid == QID_JULIAN

        return content["time"].to_s, calendar, content["precision"]
      end

      # Converts a Wikidata time string into a RISM token without "*" / "+".
      def token_from_time_string(time_str)
        return nil unless time_str.is_a?(String)

        year, = parse_time_ymd(time_str)
        return nil unless year
        year.to_s
      end

      # Parses "+1616-00-00T..." into [year, month_or_nil, day_or_nil]
      def parse_time_ymd(time_str)
        m = /\A([+-])(\d{4,})-(\d{2})-(\d{2})T/.match(time_str)
        return [nil, nil, nil] unless m

        sign = m[1]
        year = m[2].to_i
        month_i = m[3].to_i
        day_i = m[4].to_i

        year = -year if sign == "-"
        month = month_i.zero? ? nil : month_i
        day   = day_i.zero? ? nil : day_i
        [year, month, day]
      end
    end
  end
end
