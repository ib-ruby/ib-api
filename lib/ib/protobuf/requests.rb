# frozen_string_literal: true

module IB
  module Protobuf
    module Requests
      module_function

      def build(name, data = {})
        data = data.data if data.respond_to?(:data)
        data = (data || {}).transform_keys(&:to_sym)
        request_class(name).new(fields(name, data))
      end

      def request_class(name)
        class_name = CLASS_NAMES.fetch(name.to_sym) do
          raise IB::TransmissionError, "#{name} has no protobuf request serializer"
        end
        ::Protobuf.const_get(class_name)
      end

      def fields(name, data)
        case name.to_sym
        when :request_ids
          { numIds: data.fetch(:number, data.fetch(:num_ids, 1)) }
        when :request_contract_data
          contract_request(data)
        when :request_market_data
          fields = { reqId: id(data), contract: Models.contract(data[:contract]), snapshot: !!data[:snapshot], regulatorySnapshot: !!data[:regulatory_snapshot], marketDataOptions: tag_values(data[:mkt_data_options]) }
          tick_list = data[:tick_list]
          tick_list = tick_list.join(',') if tick_list.is_a?(Array)
          fields[:genericTickList] = tick_list.to_s if tick_list && !tick_list.to_s.empty?
          fields
        when :cancel_market_data
          { reqId: id(data) }
        when :cancel_contract_data, :cancel_historical_data, :cancel_real_time_bars, :cancel_head_timestamp, :cancel_histogram_data, :cancel_tick_by_tick_data, :cancel_scanner_subscription, :cancel_positions_multi, :cancel_account_updates_multi, :cancel_account_summary, :cancel_pnl, :cancel_pnl_single
          { reqId: id(data) }
        when :request_managed_accounts, :request_open_orders, :request_all_open_orders, :request_positions, :cancel_positions, :request_news_providers, :cancel_news_bulletins, :request_scanner_parameters, :request_current_time, :request_family_codes
          {}
        when :request_auto_open_orders
          { autoBind: !!data[:auto_bind] }
        when :request_completed_orders
          { apiOnly: boolean(data[:api_only]) }
        when :request_executions
          { reqId: id(data), executionFilter: { clientId: data[:client_id], acctCode: data[:account], time: data[:time], symbol: data[:symbol], secType: data[:sec_type], exchange: data[:exchange], side: data[:side] }.compact }
        when :place_order
          { orderId: data.fetch(:local_id), contract: Models.contract(data[:contract]), order: Models.order(data[:order]) }
        when :cancel_order
          { orderId: data.fetch(:local_id), orderCancel: ::Protobuf::OrderCancel.new }
        when :request_global_cancel
          {}
        when :request_historical_data
          { reqId: id(data), contract: Models.contract(data[:contract]), endDateTime: data[:end_date_time].to_s, barSizeSetting: bar_size(data[:bar_size]), duration: data[:duration].to_s, useRTH: !!data[:use_rth], whatToShow: data[:what_to_show].to_s.upcase, formatDate: data.fetch(:format_date, 2), keepUpToDate: !!data[:keep_up_to_date], chartOptions: tag_values(data[:chart_options]) }
        when :request_real_time_bars
          { reqId: id(data), contract: Models.contract(data[:contract]), barSize: data.fetch(:bar_size, 5), whatToShow: data[:what_to_show].to_s.upcase, useRTH: !!data[:use_rth], realTimeBarsOptions: tag_values(data[:options]) }
        when :request_head_timestamp
          { reqId: id(data), contract: Models.contract(data[:contract]), whatToShow: data.fetch(:what_to_show, "Trades").to_s, useRTH: !!data[:use_rth], formatDate: data.fetch(:format_date, 2) }
        when :request_histogram_data
          { reqId: id(data), contract: Models.contract(data[:contract]), useRTH: !!data[:use_rth], timePeriod: data[:time_period].to_s }
        when :request_account_data
          { subscribe: data.fetch(:subscribe, true), acctCode: data[:account_code].to_s }
        when :request_account_summary
          { reqId: id(data), group: data.fetch(:group, "All"), tags: data[:tags].to_s }
        when :request_positions_multi
          { reqId: id(data), account: data.fetch(:account, "ALL"), modelCode: data[:model_code].to_s }
        when :request_account_updates_multi
          { reqId: id(data), account: data.fetch(:account, "ALL"), modelCode: data[:model_code].presence, ledgerAndNLV: !!data[:ledger_and_nlv] }.compact
        when :request_news_bulletins
          { allMessages: !!data[:all_messages] }
        when :request_news_article
          { reqId: id(data), providerCode: data[:provider_code].to_s, articleId: data[:article_id].to_s, newsArticleOptions: tag_values(data[:options]) }
        when :request_historical_news
          { reqId: id(data), conId: data[:con_id], providerCodes: data[:provider_code].to_s, startDateTime: data[:start].to_s, endDateTime: data[:end_date_time].to_s, totalResults: data[:total_results], historicalNewsOptions: tag_values(data[:options]) }.compact
        when :request_market_depth
          { reqId: id(data), contract: Models.contract(data[:contract]), numRows: data[:num_rows], isSmartDepth: !!data[:is_smart_depth], marketDepthOptions: tag_values(data[:mkt_data_options]) }.compact
        when :cancel_market_depth
          { reqId: id(data) }
        when :request_sec_def_opt_params
          { reqId: id(data), underlyingSymbol: data[:symbol].to_s, futFopExchange: data[:exchange].to_s, underlyingSecType: data[:sec_type].to_s, underlyingConId: data[:con_id] }.compact
        when :request_market_depth_exchanges
          {}
        when :request_market_data_type
          { marketDataType: IB::MARKET_DATA_TYPES.key(data[:market_data_type]) || data[:market_data_type] }
        when :set_server_log_level
          { logLevel: data[:log_level] }
        when :request_fa
          { faDataType: data[:fa_data_type] || 1 }
        when :replace_fa
          { reqId: id(data), faDataType: data[:fa_data_type], xml: data[:xml].to_s }.compact
        when :exercise_options
          { orderId: id(data), contract: Models.contract(data[:contract]), exerciseAction: data[:exercise_action].to_i, exerciseQuantity: data[:exercise_quantity].to_i, account: data[:account].to_s, override: !!data[:override] }.compact
        when :request_calc_implied_volatility
          { reqId: id(data), contract: Models.contract(data[:contract]), optionPrice: data[:option_price].to_f, underPrice: data[:under_price].to_f, impliedVolatilityOptions: tag_values(data[:implied_volatility_options]) }
        when :request_calculate_option_price
          { reqId: id(data), contract: Models.contract(data[:contract]), volatility: data[:volatility].to_f, underPrice: data[:under_price].to_f, optionPriceOptions: tag_values(data[:option_price_options]) }
        when :cancel_calc_implied_volatility, :cancel_calculate_option_price
          { reqId: id(data) }
        when :request_scanner_subscription
          { reqId: id(data), scannerSubscription: scanner_fields(data) }
        else
          raise IB::TransmissionError, "#{name} has no protobuf request serializer"
        end
      end

      def id(data)
        data[:request_id] || data[:ticker_id] || data[:id] || data[:order_id] || data[:local_id] || next_request_id
      end

      # Ticks are matched to their request by this id, so a repeat request must not
      # reuse one -- random ids made a retried request consume the previous stream.
      def next_request_id
        connection = IB::Connection.current
        connection.respond_to?(:next_request_id) ? connection.next_request_id : rand(9_999)
      end

      # TWS wants the setting string, IB::BAR_SIZES symbols are the ib-ruby dialect
      def bar_size(value)
        IB::BAR_SIZES.key(value) || value.to_s
      end

      def contract_request(data)
        { reqId: id(data), contract: Models.contract(data[:contract]) }
      end

      # ScannerSubscription has no defaults: a filter which is not part of the query has to
      # be omitted rather than sent as 0/""/UNSET, as TWS evaluates whatever it receives.
      def scanner_fields(data)
        fields = {}
        SCANNER_FIELDS.each do |field, (name, type)|
          value = data[field]
          next if unset?(value)

          fields[name] = case type
                         when :int then value.to_i
                         when :float then value.to_f
                         when :bool then boolean(value)
                         else value.to_s
                         end
        end
        fields[:scannerSubscriptionFilterOptions] = tag_values(data[:scanner_subscription_filter_options])
        fields[:scannerSubscriptionOptions] = tag_values(data[:scanner_subscription_options])
        fields
      end

      # the API uses these as "not set" markers; the protobuf messages use optionality
      def unset?(value)
        return true if value.nil?
        return true if value.respond_to?(:empty?) && value.empty?

        IB::Protobuf::UNSET_VALUES.include?(value)
      end

      def boolean(value)
        return value if value == true || value == false

        !(value.to_s.strip.casecmp('false').zero? || value.to_i.zero?)
      end

      def tag_values(value)
        return {} unless value
        return value if value.is_a?(Hash)

        value.to_h { |entry| [entry[:tag].to_s, entry[:value].to_s] }
      end

      # field name => [ protobuf field, type ]
      SCANNER_FIELDS = {
        number_of_rows: [:numberOfRows, :int],
        instrument: [:instrument, :string],
        location_code: [:locationCode, :string],
        scan_code: [:scanCode, :string],
        above_price: [:abovePrice, :float],
        below_price: [:belowPrice, :float],
        above_volume: [:aboveVolume, :int],
        market_cap_above: [:marketCapAbove, :float],
        market_cap_below: [:marketCapBelow, :float],
        moody_rating_above: [:moodyRatingAbove, :string],
        moody_rating_below: [:moodyRatingBelow, :string],
        sp_rating_above: [:spRatingAbove, :string],
        sp_rating_below: [:spRatingBelow, :string],
        maturity_date_above: [:maturityDateAbove, :string],
        maturity_date_below: [:maturityDateBelow, :string],
        coupon_rate_above: [:couponRateAbove, :float],
        coupon_rate_below: [:couponRateBelow, :float],
        exclude_convertible: [:excludeConvertible, :bool],
        average_option_volume_above: [:averageOptionVolumeAbove, :int],
        scanner_setting_pairs: [:scannerSettingPairs, :string],
        stock_type_filter: [:stockTypeFilter, :string]
      }.freeze

      CLASS_NAMES = {
        request_market_data: :MarketDataRequest,
        cancel_market_data: :CancelMarketData,
        place_order: :PlaceOrderRequest,
        cancel_order: :CancelOrderRequest,
        request_open_orders: :OpenOrdersRequest,
        request_account_data: :AccountDataRequest,
        request_executions: :ExecutionRequest,
        request_ids: :IdsRequest,
        request_contract_data: :ContractDataRequest,
        request_market_depth: :MarketDepthRequest,
        cancel_market_depth: :CancelMarketDepth,
        request_news_bulletins: :NewsBulletinsRequest,
        cancel_news_bulletins: :CancelNewsBulletins,
        set_server_log_level: :SetServerLogLevelRequest,
        request_auto_open_orders: :AutoOpenOrdersRequest,
        request_all_open_orders: :AllOpenOrdersRequest,
        request_completed_orders: :CompletedOrdersRequest,
        request_managed_accounts: :ManagedAccountsRequest,
        request_fa: :FARequest,
        replace_fa: :FAReplace,
        request_historical_data: :HistoricalDataRequest,
        exercise_options: :ExerciseOptionsRequest,
        request_scanner_subscription: :ScannerSubscriptionRequest,
        cancel_scanner_subscription: :CancelScannerSubscription,
        request_scanner_parameters: :ScannerParametersRequest,
        cancel_historical_data: :CancelHistoricalData,
        request_current_time: :CurrentTimeRequest,
        request_real_time_bars: :RealTimeBarsRequest,
        cancel_real_time_bars: :CancelRealTimeBars,
        request_calc_implied_volatility: :CalculateImpliedVolatilityRequest,
        request_calculate_option_price: :CalculateOptionPriceRequest,
        cancel_calc_implied_volatility: :CancelCalculateImpliedVolatility,
        cancel_calculate_option_price: :CancelCalculateOptionPrice,
        request_global_cancel: :GlobalCancelRequest,
        request_market_data_type: :MarketDataTypeRequest,
        request_positions: :PositionsRequest,
        request_account_summary: :AccountSummaryRequest,
        cancel_account_summary: :CancelAccountSummary,
        cancel_positions: :CancelPositions,
        request_positions_multi: :PositionsMultiRequest,
        cancel_positions_multi: :CancelPositionsMulti,
        request_account_updates_multi: :AccountUpdatesMultiRequest,
        cancel_account_updates_multi: :CancelAccountUpdatesMulti,
        request_sec_def_opt_params: :SecDefOptParamsRequest,
        request_family_codes: :FamilyCodesRequest,
        request_market_depth_exchanges: :MarketDepthExchangesRequest,
        request_news_article: :NewsArticleRequest,
        request_news_providers: :NewsProvidersRequest,
        request_historical_news: :HistoricalNewsRequest,
        request_head_timestamp: :HeadTimestampRequest,
        request_histogram_data: :HistogramDataRequest,
        cancel_histogram_data: :CancelHistogramData,
        cancel_head_timestamp: :CancelHeadTimestamp,
        cancel_pnl: :CancelPnL,
        cancel_pnl_single: :CancelPnLSingle,
        cancel_tick_by_tick_data: :CancelTickByTick,
        cancel_contract_data: :CancelContractData
      }.freeze
    end
  end
end
