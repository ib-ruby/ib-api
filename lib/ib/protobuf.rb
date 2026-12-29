# frozen_string_literal: true

require "socket"
require "timeout"
require "rexml/document"
require "google/protobuf"
require_relative "protobuf/messages"
require_relative "protobuf/message_ids"
require_relative "protobuf/requests"
require_relative "protobuf/message_adapter"

module IB
  module Protobuf
    MESSAGE_ID_OFFSET = 200
    MIN_SERVER_VERSION = 201
    RAW_MESSAGE_ID_VERSION = 201
    HEADER_LENGTH = 4
    CLIENT_VERSION_RANGE = "v#{MIN_CLIENT_VER}..#{MAX_CLIENT_VER}"
    UNSET_INTEGER = 2**31 - 1
    UNSET_LONG = 2**63 - 1
    UNSET_DOUBLE = Float::MAX
    UNSET_VALUES = [UNSET_INTEGER, UNSET_LONG, UNSET_DOUBLE].freeze

    class Frame
      attr_reader :message_id, :payload, :protobuf

      def initialize(message_id, payload = "".b, protobuf: false)
        @message_id = message_id
        @payload = payload
        @protobuf = protobuf
      end

      def protobuf?
        @protobuf
      end

      def self.decode(data, server_version:)
        raise ArgumentError, "legacy text framing is not supported" if server_version.to_i < RAW_MESSAGE_ID_VERSION

        raise ArgumentError, "incomplete frame header" if data.bytesize < HEADER_LENGTH

        length = data.unpack1("N")
        raise ArgumentError, "incomplete frame payload" if data.bytesize < HEADER_LENGTH + length

        body = data.byteslice(HEADER_LENGTH, length)
        raise ArgumentError, "incomplete frame message id" if body.bytesize < HEADER_LENGTH

        wire_id = body.unpack1("N")
        protobuf = wire_id > MESSAGE_ID_OFFSET
        message_id = protobuf ? wire_id - MESSAGE_ID_OFFSET : wire_id
        payload = body.byteslice(HEADER_LENGTH..) || "".b

        new(message_id, payload, protobuf: protobuf)
      end

      def encode(server_version:)
        body = protobuf ? [MessageIds.protobuf_id(message_id)].pack("N") + payload : [message_id].pack("N") + payload
        [body.bytesize].pack("N") + body
      end
    end

    class StreamParser
      def initialize(server_version)
        @server_version = server_version
        @buffer = "".b
      end

      def append(data)
        @buffer << data
        frames = []
        frames << consume while complete_frame?
        frames
      end

      private

      def complete_frame?
        @buffer.bytesize >= HEADER_LENGTH &&
          @buffer.bytesize >= HEADER_LENGTH + @buffer.unpack1("N")
      end

      def consume
        length = @buffer.unpack1("N")
        frame = Frame.decode(@buffer.byteslice(0, HEADER_LENGTH + length), server_version: @server_version)
        @buffer = @buffer.byteslice(HEADER_LENGTH + length..) || "".b
        frame
      end
    end

    module Encoder
      module_function

      def frame(message_name, message, server_version:)
        message_name = message_name.to_sym
        base_id = MessageIds::OUTGOING.fetch(message_name)
        Frame.new(base_id, message.to_proto, protobuf: ServerVersions.protobuf?(message_name, server_version))
      end
    end

    module Decoder
      module_function

      def message_classes
        @message_classes ||= MessageIds::INCOMING.transform_values do |name|
          ::Protobuf.const_get(name)
        end
      end

      def decode(frame)
        raise ArgumentError, "not a protobuf frame" unless frame.protobuf

        message_class = message_classes.fetch(frame.message_id) do
          raise ArgumentError, "unsupported incoming protobuf message id: #{frame.message_id}"
        end
        message_class.decode(frame.payload)
      end
    end

    module Models
      module_function

      def contract_fields(contract)
        return contract_fields_from_hash(contract) if contract.is_a?(Hash)

        contract = contract.attributes.transform_keys(&:to_sym)
        contract_fields_from_hash(contract)
      end

      def contract_fields_from_hash(contract)
        {
          conId: positive_or_zero_integer(contract[:con_id]),
          symbol: nonempty(contract[:symbol]),
          secType: contract_sec_type(contract),
          lastTradeDateOrContractMonth: contract_expiry(contract[:expiry] || contract[:last_trading_day]),
          strike: float_or_nil(contract[:strike]),
          right: nonempty(contract[:right]),
          multiplier: float_or_nil(contract[:multiplier]),
          exchange: nonempty(contract[:exchange]),
          primaryExch: nonempty(contract[:primary_exchange]),
          currency: nonempty(contract[:currency]),
          localSymbol: nonempty(contract[:local_symbol]),
          tradingClass: nonempty(contract[:trading_class]),
          secIdType: nonempty(contract[:sec_id_type]),
          secId: nonempty(contract[:sec_id]),
          includeExpired: true_if(contract[:include_expired])
        }.compact
      end

      def contract_sec_type(contract)
        value = contract[:sec_type]
        IB::CODES.fetch(:sec_type).fetch(value) { nonempty(value) }
      end

      # TWS takes yyyyMM or yyyyMMdd here, while the models hand the expiry over as a
      # String in either form (verify, OSI codes), as "YYYY-MM-DD" (Option#next_expiry)
      # or as a Date/Time (SecDefOptParams expirations).
      def contract_expiry(value)
        value = nonempty(value)
        return nil if value.nil?
        return value.strftime("%Y%m%d") if value.respond_to?(:strftime)

        text = value.to_s
        return text if text.match?(/\A\d{6}(\d{2})?\z/)

        begin
          Date.parse(text).strftime("%Y%m%d")
        rescue Date::Error
          text
        end
      end

      def nonempty(value)
        value unless value.nil? || value.to_s.empty? || value == :none
      end

      def enum_code(value, type)
        return unless value && value.to_s != ""

        IB::CODES.fetch(type, {}).fetch(value) { value.is_a?(Numeric) ? value.to_i : nonempty(value) }
      end

      def integer_or_nil(value)
        number = value.to_i unless value.nil? || value.to_s.empty?
        number unless number == UNSET_INTEGER || number == UNSET_LONG
      end

      def positive_or_zero_integer(value)
        number = integer_or_nil(value)
        number if number&.positive?
      end

      def float_or_nil(value)
        return if value.nil?
        return value.to_f if value.is_a?(Numeric) && value != UNSET_DOUBLE
        return unless value.is_a?(String) && value.match?(/\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)\z/)

        number = Float(value)
        number unless number == UNSET_DOUBLE
      rescue ArgumentError
        nil
      end

      def true_if(value)
        true if value
      end

      def contract(contract)
        ::Protobuf::Contract.new(contract_fields(contract))
      end

      def order_fields(order)
        attributes = order.is_a?(Hash) ? order.transform_keys(&:to_sym) : order.attributes.transform_keys(&:to_sym)
        order_type = code(attributes[:order_type], :order_type)
        volatility_order = %w[VOL VOLATILITY].include?(order_type)
        supplied = order.is_a?(Hash) ? attributes.keys : order.attributes.keys
        fields = {
          clientId: integer_or_nil(attributes[:client_id]),
          orderId: integer_or_nil(attributes[:local_id]),
          permId: integer_or_nil(attributes[:perm_id]),
          parentId: supplied.include?(:parent_id) ? integer_or_nil(attributes[:parent_id]) : nil,
          action: order_action(attributes),
          totalQuantity: nonempty(attributes[:total_quantity] || attributes[:quantity]).to_s,
          transmit: true_if(attributes.key?(:transmit) ? attributes[:transmit] : true),
          displaySize: nonnegative_integer(attributes[:display_size]),
          orderType: order_type,
          lmtPrice: float_or_nil(attributes[:limit_price]),
          auxPrice: float_or_nil(attributes[:aux_price]),
          tif: code(attributes[:tif], :tif),
          account: nonempty(attributes[:account]),
          settlingFirm: nonempty(attributes[:settling_firm]),
          clearingAccount: nonempty(attributes[:clearing_account]),
          clearingIntent: nonempty(attributes[:clearing_intent]),
          allOrNone: true_if(attributes[:all_or_none]),
          blockOrder: true_if(attributes[:block_order]),
          hidden: true_if(attributes[:hidden]),
          outsideRth: true_if(attributes[:outside_rth]),
          sweepToFill: true_if(attributes[:sweep_to_fill]),
          percentOffset: float_or_nil(attributes[:percent_offset]),
          trailingPercent: float_or_nil(attributes[:trailing_percent]),
          trailStopPrice: float_or_nil(attributes[:trail_stop_price]),
          minQty: supplied.include?(:min_quantity) ? integer_or_nil(attributes[:min_quantity]) : nil,
          goodAfterTime: nonempty(attributes[:good_after_time]),
          goodTillDate: nonempty(attributes[:good_till_date]),
          ocaGroup: nonempty(attributes[:oca_group]),
          orderRef: nonempty(attributes[:order_ref]),
          rule80A: nonempty(attributes[:rule_80a]),
          ocaType: supplied.include?(:oca_type) ? enum_code(attributes[:oca_type], :oca_type) : nil,
          triggerMethod: supplied.include?(:trigger_method) ? enum_code(attributes[:trigger_method], :trigger_method) : nil,
          activeStartTime: nonempty(attributes[:active_start_time]),
          activeStopTime: nonempty(attributes[:active_stop_time]),
          faGroup: nonempty(attributes[:fa_group]),
          faMethod: nonempty(attributes[:fa_method]),
          faPercentage: nonempty(attributes[:fa_percentage]),
          volatility: float_or_nil(attributes[:volatility]),
          volatilityType: volatility_order ? volatility_type(attributes[:volatility_type]) : nil,
          continuousUpdate: true_if(attributes[:continuous_update].to_i != 0),
          referencePriceType: nonnegative_integer(attributes[:reference_price_type]),
          deltaNeutralOrderType: nonempty(attributes[:delta_neutral_order_type]),
          deltaNeutralAuxPrice: float_or_nil(attributes[:delta_neutral_aux_price]),
          deltaNeutralConId: nonnegative_integer(attributes[:delta_neutral_con_id]),
          deltaNeutralSettlingFirm: nonempty(attributes[:delta_neutral_settling_firm]),
          deltaNeutralClearingAccount: nonempty(attributes[:delta_neutral_clearing_account]),
          deltaNeutralClearingIntent: nonempty(attributes[:delta_neutral_clearing_intent]),
          deltaNeutralOpenClose: nonempty(attributes[:delta_neutral_open_close]),
          deltaNeutralShortSale: true_if(attributes[:delta_neutral_short_sale]),
          deltaNeutralShortSaleSlot: nonnegative_integer(attributes[:delta_neutral_short_sale_slot]),
          deltaNeutralDesignatedLocation: nonempty(attributes[:delta_neutral_designated_location]),
          scaleInitLevelSize: nonnegative_integer(attributes[:scale_init_level_size]),
          scaleSubsLevelSize: nonnegative_integer(attributes[:scale_subs_level_size]),
          scalePriceIncrement: float_or_nil(attributes[:scale_price_increment]),
          scalePriceAdjustValue: float_or_nil(attributes[:scale_price_adjust_value]),
          scalePriceAdjustInterval: nonnegative_integer(attributes[:scale_price_adjust_interval]),
          scaleProfitOffset: float_or_nil(attributes[:scale_profit_offset]),
          scaleAutoReset: true_if(attributes[:scale_auto_reset]),
          scaleInitPosition: nonnegative_integer(attributes[:scale_init_position]),
          scaleInitFillQty: nonnegative_integer(attributes[:scale_init_fill_qty]),
          scaleRandomPercent: true_if(attributes[:scale_random_percent]),
          scaleTable: nonempty(attributes[:scale_table]),
          hedgeType: nonempty(attributes[:hedge_type]),
          hedgeParam: hedge_param(attributes[:hedge_param]),
          algoStrategy: nonempty(attributes[:algo_strategy]),
          algoParams: stringify_map(attributes[:algo_params]),
          algoId: nonempty(attributes[:algo_id]),
          smartComboRoutingParams: stringify_map(attributes[:smart_combo_routing_params]),
          whatIf: true_if(attributes[:what_if]),
          overridePercentageConstraints: true_if(attributes[:override_percentage_constraints]),
          openClose: supplied.include?(:open_close) ? open_close(attributes[:open_close]) : nil,
          origin: supplied.include?(:origin) ? enum_code(attributes[:origin], :origin) : nil,
          shortSaleSlot: supplied.include?(:short_sale_slot) ? enum_code(attributes[:short_sale_slot], :short_sale_slot) : nil,
          designatedLocation: nonempty(attributes[:designated_location]),
          exemptCode: supplied.include?(:exempt_code) ? integer_or_nil(attributes[:exempt_code]) : nil,
          discretionaryAmt: supplied.include?(:discretionary_amount) ? float_or_nil(attributes[:discretionary_amount]) : nil,
          startingPrice: float_or_nil(attributes[:starting_price]),
          stockRefPrice: float_or_nil(attributes[:stock_ref_price]),
          delta: float_or_nil(attributes[:delta]),
          stockRangeLower: float_or_nil(attributes[:stock_range_lower]),
          stockRangeUpper: float_or_nil(attributes[:stock_range_upper]),
          referenceContractId: nonnegative_integer(attributes[:reference_contract_id]),
          peggedChangeAmount: float_or_nil(attributes[:pegged_change_amount]),
          isPeggedChangeAmountDecrease: supplied.include?(:is_pegged_change_amount_decrease) ? true_if(attributes[:is_pegged_change_amount_decrease]) : nil,
          referenceChangeAmount: float_or_nil(attributes[:reference_change_amount]),
          referenceExchangeId: nonempty(attributes[:reference_exchange_id]),
          optOutSmartRouting: true_if(attributes[:opt_out_smart_routing]),
          notHeld: true_if(attributes[:not_held]),
          solicited: true_if(attributes[:solicided]),
          randomizeSize: true_if(attributes[:random_size]),
          randomizePrice: true_if(attributes[:random_price]),
          modelCode: nonempty(attributes[:model_code]),
          extOperator: nonempty(attributes[:ext_operator]),
          softDollarTier: if attributes[:soft_dollar_tier_name] || attributes[:soft_dollar_tier_value]
                            ::Protobuf::SoftDollarTier.new(name: nonempty(attributes[:soft_dollar_tier_name]),
                                                           value: nonempty(attributes[:soft_dollar_tier_value]),
                                                           displayName: nonempty(attributes[:soft_dollar_tier_display_name]))
                          end,
          cashQty: float_or_nil(attributes[:cash_qty]),
          mifid2DecisionMaker: nonempty(attributes[:mifid_2_decision_maker]),
          mifid2DecisionAlgo: nonempty(attributes[:mifid_2_decision_algo]),
          mifid2ExecutionTrader: nonempty(attributes[:mifid_2_execution_maker]),
          mifid2ExecutionAlgo: nonempty(attributes[:mifid_2_execution_algo]),
          dontUseAutoPriceForHedge: true_if(attributes[:dont_use_auto_price_for_hedge]),
          isOmsContainer: true_if(attributes[:is_oms_container] || attributes[:is_O_ms_container]),
          discretionaryUpToLimitPrice: true_if(attributes[:discretionary_up_to_limit_price]),
          autoCancelParent: true_if(attributes[:auto_cancel_parent]),
          autoCancelDate: nonempty(attributes[:auto_cancel_date]),
          usePriceMgmtAlgo: if supplied.include?(:use_price_management_algo) && !attributes[:use_price_management_algo].to_s.empty?
                              true_if(attributes[:use_price_management_algo]) ? 1 : 0
                            end,
          duration: nonnegative_integer(attributes[:duration]),
          postToAts: nonnegative_integer(attributes[:post_to_ats]),
          advancedErrorOverride: nonempty(attributes[:advanced_order_reject]),
          manualOrderTime: nonempty(attributes[:manual_order_time]),
          customerAccount: nonempty(attributes[:customer_account]),
          professionalCustomer: true_if(attributes[:professional_account]),
          includeOvernight: true_if(attributes[:include_overnight]),
          conditionsIncludeOvernight: true_if(attributes[:conditions_include_overnight]),
          includeEarly: true_if(attributes[:include_early]),
          conditionsIncludeEarly: true_if(attributes[:conditions_include_early]),
          conditions: conditions(order.respond_to?(:conditions) ? order.conditions : attributes[:conditions]),
          conditionsIgnoreRth: true_if(attributes[:conditions_ignore_rth]),
          conditionsCancelOrder: true_if(attributes[:conditions_cancel_order])
        }.compact
        DEFAULT_ORDER_VALUES.each do |field, default|
          fields.delete(field) if fields[field] == default
        end
        fields.delete(:algoParams) if fields[:algoParams].empty?
        fields.delete(:smartComboRoutingParams) if fields[:smartComboRoutingParams].empty?
        fields.delete(:continuousUpdate) unless fields[:continuousUpdate]
        fields
      end

      DEFAULT_ORDER_VALUES = {
        parentId: 0,
        minQty: 0,
        ocaType: 0,
        triggerMethod: 0,
        openClose: "O",
        origin: 0,
        shortSaleSlot: 0,
        exemptCode: -1,
        discretionaryAmt: 0.0,
        referenceContractId: 0,
        peggedChangeAmount: 0.0,
        referenceChangeAmount: 0.0
      }.freeze

      def volatility_type(value)
        case value
        when :daily, "daily", 1 then 1
        when :annual, "annual", 2 then 2
        else nonnegative_integer(value)
        end
      end

      def nonnegative_integer(value)
        number = integer_or_nil(value)
        number if number && number >= 0
      end

      def condition_operator(value)
        case value.to_s
        when "true", "1", ">=" then true
        when "false", "0", "<=" then false
        else value.to_s == ">="
        end
      end

      def condition_integer(value)
        return if value.nil? || value.to_s.empty?

        number = value.is_a?(Numeric) ? value : Float(value)
        unless number.finite? && number == number.to_i
          raise ArgumentError, "MarginCondition percent must be an integer for protobuf int32"
        end

        integer_or_nil(number.to_i)
      end

      def condition_time(value)
        return nonempty(value) unless value.respond_to?(:strftime)

        if defined?(DateTime) && value.is_a?(DateTime)
          value.gmtime.strftime("%Y%m%d %H:%M:%S %Z")
        else
          value.strftime("%Y%m%d %H:%M:%S")
        end
      end

      def code(value, type)
        IB::CODES.fetch(type).fetch(value) { nonempty(value) }
      end

      def conditions(conditions)
        conditions.map { |condition| condition(condition) } unless conditions.to_a.empty?
      end

      def condition(condition)
        fields = {
          type: condition.condition_type,
          isConjunctionConnection: condition.conjunction_connection.to_s.to_sym == :and,
          exchange: nonempty(condition.contract&.exchange)
        }
        if condition.is_a?(IB::ExecutionCondition)
          fields[:secType] = contract_sec_type(condition.contract)
          fields[:symbol] = nonempty(condition.contract&.symbol)
          fields[:exchange] = nonempty(condition.contract&.primary_exchange) || fields[:exchange]
        else
          fields[:isMore] = condition_operator(condition.operator)
          fields[:conId] = positive_or_zero_integer(condition.contract&.con_id)
        end
        case condition
        when IB::PriceCondition
          fields[:price] = float_or_nil(condition.price)
          fields[:triggerMethod] = nonnegative_integer(enum_code(condition.trigger_method, :trigger_method))
        when IB::TimeCondition then fields[:time] = condition_time(condition.time)
        when IB::MarginCondition then fields[:percent] = condition_integer(condition.percent)
        when IB::VolumeCondition then fields[:volume] = integer_or_nil(condition.volume)
        when IB::PercentChangeCondition then fields[:changePercent] = float_or_nil(condition.percent_change)
        end
        fields.compact
      end

      def open_close(value)
        { 0 => "S", 1 => "O", 2 => "C", 3 => "U" }[integer_or_nil(value)]
      end

      def order_action(order)
        action = order[:side].to_s.upcase
        return "SSHORTX" if action == "X"
        return "SSHORT" if action == "T"

        { "B" => "BUY", "BUY" => "BUY", "S" => "SELL", "SELL" => "SELL" }.fetch(action) { nonempty(action) }
      end

      def hedge_param(value)
        return if value.nil? || (value.respond_to?(:empty?) && value.empty?)

        value = value.flatten.join("=") if value.is_a?(Array)
        value.to_s.presence
      end

      def stringify_map(map)
        return {} if map.blank?

        map.to_h { |key, value| [key.to_s, value.to_s] }
      end

      def order(order)
        fields = order_fields(order)
        order_type = fields[:orderType].to_s.upcase
        return ::Protobuf::Order.new(fields) unless %w[VOL VOLATILITY].include?(order_type)

        ::Protobuf::Order.new(fields)
      end

      def from_contract(message)
        return nil unless message.contract

        value = message.contract
        IB::Contract.new(
          con_id: value.conId,
          symbol: value.symbol,
          sec_type: value.secType,
          expiry: value.lastTradeDateOrContractMonth,
          strike: value.strike,
          right: value.right,
          multiplier: value.multiplier,
          exchange: value.exchange,
          primary_exchange: value.primaryExch,
          currency: value.currency,
          local_symbol: value.localSymbol,
          trading_class: value.tradingClass,
          sec_id_type: value.secIdType,
          sec_id: value.secId,
          include_expired: value.includeExpired
        )
      end

      def from_order(message)
        IB::Order.new(
          client_id: message.clientId,
          local_id: message.orderId,
          perm_id: message.permId,
          parent_id: message.parentId,
          order_ref: message.orderRef.presence,
          algo_strategy: message.algoStrategy.presence,
          algo_params: message.algoParams.to_h,
          algo_id: message.algoId.presence,
          side: { "BUY" => :buy, "SELL" => :sell, "SSHORT" => :short, "SSHORTX" => :short_exempt }[message.action] || message.action.downcase.to_sym,
          total_quantity: message.totalQuantity.to_d,
          display_size: message.displaySize,
          order_type: IB::CODES[:order_type].key(message.orderType) || message.orderType.downcase.to_sym,
          limit_price: message.lmtPrice,
          aux_price: message.auxPrice,
          tif: IB::CODES[:tif].key(message.tif) || message.tif.downcase.to_sym,
          account: message.account,
          clearing_intent: IB::VALUES[:clearing_intent].key(message.clearingIntent) || message.clearingIntent,
          all_or_none: message.allOrNone,
          outside_rth: message.outsideRth,
          what_if: message.whatIf,
          transmit: message.transmit
        )
      end
    end

    class Client
      attr_reader :server_version, :next_order_id

      def initialize(host: "127.0.0.1", port: 4002, client_id: 1, connect: true, socket: nil)
        @host = host
        @port = port
        @client_id = client_id
        @socket = socket
        @subscriptions = Hash.new { |hash, key| hash[key] = [] }
        @server_version = nil
        @next_order_id = nil
        connect! if connect
      end

      def connect!
        @socket ||= TCPSocket.new(@host, @port)
        handshake
        @parser = StreamParser.new(@server_version)
        send(:start_api, ::Protobuf::StartApiRequest.new(clientId: @client_id, optionalCapabilities: ""))
        self
      end

      def close
        @socket&.close unless @socket&.closed?
      rescue IOError, Errno::EBADF
        nil
      end

      def send(message_name, message)
        raise IB::ConnectionError, "not connected" unless @server_version
        unless ServerVersions.protobuf?(message_name, @server_version)
          raise IB::TransmissionError, "#{message_name} does not support protobuf on server version #{@server_version}"
        end

        frame = Encoder.frame(message_name, message, server_version: @server_version)
        @socket.write(frame.encode(server_version: @server_version))
        frame
      end

      def request_ids(number = 1)
        send(:request_ids, ::Protobuf::IdsRequest.new(numIds: number))
      end

      def request_managed_accounts
        send(:request_managed_accounts, ::Protobuf::ManagedAccountsRequest.new)
      end

      def request_contract_data(request_id, contract)
        send(:request_contract_data, ::Protobuf::ContractDataRequest.new(reqId: request_id, contract: Models.contract(contract)))
      end

      def cancel_contract_data(request_id)
        send(:cancel_contract_data, ::Protobuf::CancelContractData.new(reqId: request_id))
      end

      def request_market_data(request_id, contract, generic_tick_list: "", snapshot: false, regulatory_snapshot: false)
        send(:request_market_data, ::Protobuf::MarketDataRequest.new(
          reqId: request_id,
          contract: Models.contract(contract),
          genericTickList: generic_tick_list,
          snapshot: snapshot,
          regulatorySnapshot: regulatory_snapshot
        ))
      end

      def cancel_market_data(request_id)
        send(:cancel_market_data, ::Protobuf::CancelMarketData.new(reqId: request_id))
      end

      def place_order(order_id, contract, order)
        message = ::Protobuf::PlaceOrderRequest.new(
          orderId: order_id,
          contract: Models.contract(contract),
          order: Models.order(order)
        )
        send(:place_order, message)
      end

      def cancel_order(order_id, order_cancel = ::Protobuf::OrderCancel.new)
        message = ::Protobuf::CancelOrderRequest.new(orderId: order_id, orderCancel: order_cancel)
        send(:cancel_order, message)
      end

      def subscribe(message_name, &block)
        @subscriptions[message_name.to_sym] << block
        block
      end

      def unsubscribe(subscription)
        @subscriptions.each_value { |subscriptions| subscriptions.delete(subscription) }
      end

      def poll(timeout: 0.1)
        return [] unless @socket && !@socket.closed?

        readable = IO.select([@socket], nil, nil, timeout)
        return [] unless readable

        data = @socket.readpartial(16_384)
        frames = @parser.append(data)
        frames.each { |frame| deliver(frame) }
        frames
      rescue EOFError, Errno::ECONNRESET, IOError, Errno::EBADF
        []
      end

      private

      def handshake
        version = CLIENT_VERSION_RANGE
        @socket.write("API\0".b + [version.bytesize].pack("N") + version)
        header = read_exact(4)
        length = header.unpack1("N")
        response = read_exact(length).split("\0".b)
        @server_version = response.shift.to_i
        @remote_connect_time = response.shift
        @parser = StreamParser.new(@server_version)
      end

      def read_exact(length)
        data = "".b
        while data.bytesize < length
          chunk = @socket.read(length - data.bytesize)
          raise EOFError, "connection closed during handshake" unless chunk

          data << chunk
        end
        data
      end

      def deliver(frame)
        return unless frame.protobuf

        message = Decoder.decode(frame)
        message_name = MessageIds::INCOMING_NAMES.fetch(frame.message_id)
        @subscriptions.fetch(message_name, []).each { |subscriber| subscriber.call(message) }
        @next_order_id = message.orderId if message_name == :next_valid_id
      rescue ArgumentError => e
        raise IB::TransmissionError, e.message
      end
    end
  end
end
