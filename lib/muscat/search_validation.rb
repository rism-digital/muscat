module Muscat
  module SearchValidation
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

    # Apply the same bounds to index searches and previous/next navigation.
    # Only explicit Ruby callers can select bulk limits; request parameters
    # must never enable this option.
    def bounded_search_pagination(page, per_page, bulk: false)
      page = positive_search_integer(page, 1)
      per_page = positive_search_integer(per_page, DEFAULT_PER_PAGE)
      max_per_page = bulk ? MAX_BULK_PER_PAGE : MAX_SEARCH_PER_PAGE
      max_offset = bulk ? MAX_BULK_OFFSET : MAX_SEARCH_OFFSET

      if per_page > max_per_page || (page - 1) * per_page > max_offset
        raise ActionController::BadRequest, "Search pagination exceeds the allowed limit"
      end

      [page, per_page]
    end

    # Reject malformed values instead of letting to_i silently turn them into
    # zero or truncate them. Check at most ten decimal digits before conversion
    # to avoid parsing arbitrarily large integers just to reject them later.
    def positive_search_integer(value, default)
      return default if value.nil?

      unless (value.is_a?(String) || value.is_a?(Integer)) && value.to_s.match?(/\A[0-9]{1,10}\z/) && value.to_i.positive?
        raise ActionController::BadRequest, "Search pagination must use positive integers"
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
        raise ActionController::BadRequest, "Search filters must be a mapping"
      end
      if options.keys.size > MAX_SEARCH_FILTERS
        raise ActionController::BadRequest, "Too many search filters"
      end

      total_bytes = 0
      options.each_pair do |key, value|
        unless value.is_a?(String)
          raise ActionController::BadRequest, "Search filter values must be text"
        end
        total_bytes += key.to_s.bytesize + value.bytesize
        if value.bytesize > MAX_SEARCH_VALUE_BYTES || total_bytes > MAX_SEARCH_BYTES
          raise ActionController::BadRequest, "Search text exceeds the allowed limit"
        end
      end
    end
  end
end
