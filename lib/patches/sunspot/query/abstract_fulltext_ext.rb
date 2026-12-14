require 'sunspot/query/abstract_fulltext'

module Muscat
  module SunspotFulltextEscaping
    private

    # Nested queries are quoted by Sunspot. Escape backslashes as well as
    # quotes so user input cannot escape the surrounding query delimiter.
    def escape_quotes(value)
      return value unless value.is_a?(String)

      value.gsub(/[\\'"]/) { |character| "\\#{character}" }
    end
  end
end

Sunspot::Query::AbstractFulltext.prepend(Muscat::SunspotFulltextEscaping)
