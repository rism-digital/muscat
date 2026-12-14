module Muscat
  module SearchValidation
    # A distinct error lets controllers recover from invalid searches without
    # swallowing unrelated HTTP 400 errors elsewhere in the application.
    class InvalidSearch < ActionController::BadRequest; end

    # Preserve HTTP 400 on paths that do not use the browser recovery handler.
    ActionDispatch::ExceptionWrapper.rescue_responses[InvalidSearch.name] = :bad_request

    # Shared search configuration. These are application policy limits, not
    # measured Solr capacity limits; keep eDisMax syntax intact within them.

    # Preserve the existing default when no page size is supplied.
    DEFAULT_PER_PAGE = 30
    # Match the largest size offered by the UI while bounding how many records
    # Solr returns and Rails loads/renders in a single browser request.
    MAX_SEARCH_PER_PAGE = 1000
    # Deep pagination makes Solr collect results preceding the requested page.
    # Bound that work even when the requested page itself is small.
    MAX_SEARCH_OFFSET = 100_000
    # Preserve the existing orphan-cleanup job's 20,000-record batches.
    MAX_BULK_PER_PAGE = 20_000
    # Let trusted jobs traverse the index while keeping Solr's start parameter
    # below its signed 32-bit integer limit, with room for the batch size.
    MAX_BULK_OFFSET = 2_000_000_000
    # Bound the number of clauses assembled from independently small filters.
    MAX_SEARCH_FILTERS = 50
    # Bound the raw text passed to the parser for any one filter. Bytes measure
    # input size consistently across UTF-8 characters; this does not estimate
    # query complexity (a short wildcard query can still be expensive).
    MAX_SEARCH_VALUE_BYTES = 4096
    # Bound the combined filter names and values so many individually valid
    # filters cannot bypass the input-size budget. This is a defensive 16 KiB
    # allowance, not a measured threshold or a limit on eDisMax syntax.
    MAX_SEARCH_BYTES = 16_384

    private

    # Reject unexpected parameter shapes before string parsing. Field syntax
    # belongs to the parameter names; fulltext values remain eDisMax input.
    def validate_search_parameters!(params)
      unless params.is_a?(Hash) || params.is_a?(ActionController::Parameters)
        raise InvalidSearch, "Search parameters must be a mapping"
      end
      if params.has_key?(:order)
        order = params[:order]
        unless order.is_a?(String) && order.valid_encoding? && order.match?(/\A[a-zA-Z0-9_]+_(asc|desc)\z/)
          raise InvalidSearch, "Invalid search order"
        end
      end

      validate_search_size!(params)
      params[:q]&.each_pair do |key, value|
        name = key.to_s
        unless (key.is_a?(String) || key.is_a?(Symbol)) && name.valid_encoding? && name.match?(/\A[a-zA-Z0-9_]+\z/) && value.valid_encoding?
          raise InvalidSearch, "Invalid search filter"
        end
      end
    end

    # Despite the legacy predicate name, values can be sigla, workflow stages,
    # or booleans as well as IDs. Validate field:value structure, not integers;
    # preserve colons inside the value instead of silently truncating it.
    def parse_search_filter(value)
      field, filter_value = value.split(":", 2)
      unless field.match?(/\A[a-zA-Z0-9_]+\z/) && filter_value.present?
        raise InvalidSearch, "Search filters must use field:value"
      end

      [field, filter_value]
    end

    # The UI supplies years or ISO dates. Reject invalid dates rather than
    # silently changing them to today's date through the generic date helper.
    def parse_search_date(value)
      if value.match?(/\A[0-9]{4}\z/)
        DateTime.strptime(value, "%Y")
      elsif value.match?(/\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z/)
        DateTime.iso8601(value)
      else
        raise InvalidSearch, "Search dates must use YYYY or YYYY-MM-DD"
      end
    rescue Date::Error
      raise InvalidSearch, "Invalid search date"
    end

    # Check against Sunspot's schema before execution, rather than maintaining
    # another list of fields. Reject incompatible sort/date/equality operations
    # here so Sunspot does not fail while casting user-supplied values.
    def validate_search_fields!(fields, order, filters)
      setup = Sunspot::Setup.for(self)
      fields.each { |entry| entry[:fields].each { |name| setup.text_fields(name) } }
      if order.present? && setup.field(order[:field]).multiple?
        raise InvalidSearch, "Cannot sort by a multiple-value field"
      end
      filters.each do |name, value|
        field = setup.field(value.is_a?(Hash) ? value[:field] : name)
        if value.is_a?(Hash)
          unless field.type.is_a?(Sunspot::Type::TimeType)
            raise InvalidSearch, "Date ranges require a date field"
          end
        else
          # These fields require coordinates or Ruby classes, not string
          # equality values from a browser's field:value select filter.
          if [Sunspot::Type::LocationType, Sunspot::Type::LatlonType, Sunspot::Type::ClassType].any? { |type| field.type.is_a?(type) }
            raise InvalidSearch, "Unsupported search filter field"
          end
          # Only this conversion handles user input; do not broadly rescue
          # programming errors or failures from executing a Solr request.
          begin
            field.to_indexed(value)
          rescue ArgumentError, TypeError
            raise InvalidSearch, "Invalid search filter value"
          end
        end
      end
    rescue Sunspot::UnrecognizedFieldError
      raise InvalidSearch, "Unknown search field"
    end

    # Apply the same bounds to index searches and previous/next navigation.
    # Only explicit Ruby callers can select bulk limits; request parameters
    # must never enable this option.
    def bounded_search_pagination(page, per_page, bulk: false)
      page = positive_search_integer(page, 1)
      per_page = positive_search_integer(per_page, DEFAULT_PER_PAGE)
      max_per_page = bulk ? MAX_BULK_PER_PAGE : MAX_SEARCH_PER_PAGE
      max_offset = bulk ? MAX_BULK_OFFSET : MAX_SEARCH_OFFSET

      if per_page > max_per_page || (page - 1) * per_page > max_offset
        raise InvalidSearch, "Search pagination exceeds the allowed limit"
      end

      [page, per_page]
    end

    # Reject malformed values instead of letting to_i silently turn them into
    # zero or truncate them. Check at most ten decimal digits before conversion
    # to avoid parsing arbitrarily large integers just to reject them later.
    def positive_search_integer(value, default)
      return default if value.nil?

      unless (value.is_a?(String) || value.is_a?(Integer)) && value.to_s.match?(/\A[0-9]{1,10}\z/) && value.to_i.positive?
        raise InvalidSearch, "Search pagination must use positive integers"
      end

      value.to_i
    end

    # Bound the amount of filter input before building Solr queries. Validate
    # the mapping and text types so nested arrays/hashes cannot evade these
    # checks or reach string-only query-building code. Do not rewrite syntax.
    def validate_search_size!(params)
      options = params[:q]
      return if options.nil?

      unless options.is_a?(Hash) || options.is_a?(ActionController::Parameters)
        raise InvalidSearch, "Search filters must be a mapping"
      end
      if options.keys.size > MAX_SEARCH_FILTERS
        raise InvalidSearch, "Too many search filters"
      end

      total_bytes = 0
      options.each_pair do |key, value|
        unless value.is_a?(String)
          raise InvalidSearch, "Search filter values must be text"
        end
        total_bytes += key.to_s.bytesize + value.bytesize
        if value.bytesize > MAX_SEARCH_VALUE_BYTES || total_bytes > MAX_SEARCH_BYTES
          raise InvalidSearch, "Search text exceeds the allowed limit"
        end
      end
    end
  end
end
