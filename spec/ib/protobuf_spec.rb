# frozen_string_literal: true

require "main_helper"
require "stringio"

IB::Connection.new(host: "localhost:1").activate_plugin "order-prototypes"

RSpec.describe IB::Protobuf do
  describe IB::Protobuf::ServerVersions do
    it "uses protobuf only where the official API supports it" do
      expect(described_class.protobuf?(:request_executions, 201)).to be true
      expect(described_class.protobuf?(:request_contract_data, 204)).to be false
      expect(described_class.protobuf?(:request_contract_data, 205)).to be true
      expect(described_class.protobuf?(:start_api, 212)).to be false
      expect(described_class.protobuf?(:start_api, 213)).to be true
      expect(described_class.protobuf?(:unknown_message, 228)).to be false
    end
  end

  describe IB::Protobuf::Frame do
    it "encodes and decodes a binary protobuf frame" do
      message = ::Protobuf::StartApiRequest.new(clientId: 7, optionalCapabilities: "test")
      frame = described_class.new(71, message.to_proto, protobuf: true)

      encoded = frame.encode(server_version: 228)
      expect(encoded.unpack1("N")).to eq(encoded.bytesize - 4)
      expect(encoded.byteslice(4, 4).unpack1("N")).to eq(271)

      decoded = described_class.decode(encoded, server_version: 228)
      expect(decoded.message_id).to eq(71)
      expect(decoded).to be_protobuf
      expect(::Protobuf::StartApiRequest.decode(decoded.payload).clientId).to eq(7)
    end

    it "rejects text framing because the legacy transport is removed" do
      framed_text = [9].pack("N") + "test".b
      expect { described_class.decode([framed_text.bytesize].pack("N") + framed_text, server_version: 200) }
        .to raise_error(ArgumentError)
    end

    it "rejects incomplete frames" do
      expect { described_class.decode("\0\0".b, server_version: 228) }
        .to raise_error(ArgumentError, "incomplete frame header")
    end
  end

  describe IB::Protobuf::StreamParser do
    it "returns frames split across arbitrary socket reads" do
      first = IB::Protobuf::Frame.new(9, ::Protobuf::NextValidId.new(orderId: 42).to_proto, protobuf: true)
      second = IB::Protobuf::Frame.new(15, ::Protobuf::ManagedAccounts.new(accountsList: "DU123").to_proto, protobuf: true)
      bytes = first.encode(server_version: 228) + second.encode(server_version: 228)
      parser = described_class.new(228)

      frames = bytes.each_char.flat_map { |character| parser.append(character) }

      expect(frames.map(&:message_id)).to eq([9, 15])
      expect(::Protobuf::NextValidId.decode(frames.first.payload).orderId).to eq(42)
      expect(::Protobuf::ManagedAccounts.decode(frames.last.payload).accountsList).to eq("DU123")
    end
  end

  describe IB::Protobuf::MessageIds do
    it "maps every incoming id to a decoder class and subscription name" do
      expect(described_class::INCOMING_NAMES.keys).to match_array(described_class::INCOMING.keys)
      expect(described_class::INCOMING.keys.uniq.size).to eq(described_class::INCOMING.size)
      expect(described_class::INCOMING.values.uniq.size).to be < described_class::INCOMING.size
      described_class::INCOMING.each do |id, class_name|
        expect(::Protobuf.const_get(class_name)).to respond_to(:decode)
        expect(described_class::INCOMING_NAMES.fetch(id)).to be_a(Symbol)
      end
    end

    it "uses distinct official incoming ids for news, market data and accounts" do
      expect(described_class::INCOMING[12]).to eq("MarketDepth")
      expect(described_class::INCOMING[14]).to eq("NewsBulletin")
      expect(described_class::INCOMING[15]).to eq("ManagedAccounts")
      expect(described_class::INCOMING[59]).to eq("CommissionAndFeesReport")
    end
  end

  describe IB::Protobuf::Decoder do
    it "decodes the official incoming protobuf messages" do
      tick = ::Protobuf::TickPrice.new(reqId: 3, tickType: 1, price: 123.45, size: "2", attrMask: 0)
      frame = IB::Protobuf::Frame.new(1, tick.to_proto, protobuf: true)
      decoded = described_class.decode(frame)

      expect(decoded).to be_a(::Protobuf::TickPrice)
      expect(decoded.reqId).to eq(3)
      expect(decoded.price).to eq(123.45)
      expect(decoded.size).to eq("2")
    end
  end

  describe IB::Protobuf::MessageAdapter do
    it "decodes execution liquidation and numeric quantities" do
      execution = ::Protobuf::ExecutionDetails.new(
        reqId: 42,
        execution: ::Protobuf::Execution.new(
          orderId: 42, execId: "paper-execution", orderRef: "paper-run",
          acctNumber: "DU123", side: "BUY", shares: "1.5", price: 1.25,
          permId: 123, clientId: 7, isLiquidation: false, cumQty: "1.5", avgPrice: 1.25
        ),
        contract: ::Protobuf::Contract.new(conId: 12087792, symbol: "EUR", secType: "CASH")
      )

      adapted = described_class.wrap(11, execution)

      expect(adapted.execution.liquidation).to eq(false)
      expect(adapted.execution.quantity.to_d).to eq(1.5.to_d)
      expect(adapted.execution.order_ref).to eq("paper-run")
    end

    it "converts account value keys to symbols" do
      account_value = described_class.wrap(6, ::Protobuf::AccountValue.new(
        key: "NetLiquidation", value: "100.0", currency: "USD", accountName: "DU123"
      ))
      account_summary = described_class.wrap(63, ::Protobuf::AccountSummary.new(
        reqId: 3, account: "DU123", tag: "ExcessLiquidity", value: "50.0", currency: "USD"
      ))

      expect(account_value.account_value.key).to eq(:NetLiquidation)
      expect(account_summary.account_value.key).to eq(:ExcessLiquidity)
    end

    it "converts option-chain expirations to dates in an Array" do
      message = ::Protobuf::SecDefOptParameter.new(
        reqId: 3,
        underlyingConId: 265598,
        tradingClass: "WFC",
        multiplier: "100",
        expirations: %w[20261231 20270115],
        strikes: [70.5, 75.0]
      )

      adapted = described_class.wrap(75, message)

      expect(adapted.expirations).to be_an(Array)
      expect(adapted.expirations).to eq([Date.new(2026, 12, 31), Date.new(2027, 1, 15)])
      expect(adapted.strikes).to eq([70.5.to_d, 75.to_d])
    end

    it "reports option computations which TWS did not compute as nil" do
      uncomputed = ::Protobuf::TickOptionComputation.new(
        reqId: 3, tickType: 83, tickAttrib: 0, impliedVol: -1.0, delta: -2.0, optPrice: -1.0,
        pvDividend: -1.0, gamma: -2.0, vega: -2.0, theta: -2.0, undPrice: -1.0
      )
      computed = ::Protobuf::TickOptionComputation.new(
        reqId: 3, tickType: 83, tickAttrib: 0, impliedVol: 0.68, delta: 0.99, optPrice: 196.24,
        pvDividend: -1.0, gamma: 1.0e-8, vega: 7.4e-7, theta: -0.018, undPrice: 345.77
      )

      expect(described_class.wrap(21, uncomputed).data
                                        .values_at(:implied_volatility, :delta, :option_price, :pv_dividend, :gamma, :vega, :theta, :under_price))
        .to eq([nil] * 8)

      values = described_class.wrap(21, computed).data
      expect(values[:option_price]).to eq(196.24.to_d)
      expect(values[:delta]).to eq(0.99.to_d)
      expect(values[:pv_dividend]).to be_nil
    end

    it "preserves open-order clearing, margin, commission, and condition fields" do
      message = ::Protobuf::OpenOrder.new(
        orderId: 42,
        order: ::Protobuf::Order.new(
          clientId: 7,
          permId: 123456789,
          totalQuantity: "100.5",
          orderRef: "integration-test-2026-12-28",
          clearingIntent: "IB",
          algoStrategy: "Adaptive",
          algoParams: { "adaptivePriority" => "Patient" },
          algoId: "adaptive-id",
          discretionaryAmt: 0.25,
          conditionsCancelOrder: true,
          conditionsIgnoreRth: true,
          conditions: [
            ::Protobuf::OrderCondition.new(type: 1, isConjunctionConnection: true, isMore: true, price: 123.45, conId: 265598, exchange: "SMART"),
            ::Protobuf::OrderCondition.new(type: 5, isConjunctionConnection: false, secType: "STK", exchange: "NYSE", symbol: "GE")
          ]
        ),
        orderState: ::Protobuf::OrderState.new(
          status: "PreSubmitted",
          initMarginChange: 100.0,
          maintMarginChange: 50.0,
          equityWithLoanChange: 200.0,
          commissionAndFees: 1.25,
          commissionAndFeesCurrency: "USD"
        )
      )

      adapted = described_class.wrap(5, message)

      expect(adapted.order.clearing_intent).to eq(:ib)
      expect(adapted.order.order_ref).to eq("integration-test-2026-12-28")
      expect(adapted.order.total_quantity).to eq(100.5.to_d)
      expect(adapted.order.total_quantity.abs).to eq(100.5.to_d)
      expect(adapted.order.algo_strategy).to eq("Adaptive")
      expect(adapted.order.algo_params).to eq("adaptivePriority" => "Patient")
      expect(adapted.order.algo_id).to eq("adaptive-id")
      expect(adapted.order.discretionary_amount).to eq(0.25.to_d)
      expect(adapted.order.conditions_ignore_rth).to be(true)
      expect(adapted.order.conditions.first.conjunction_connection).to eq(:and)
      expect(adapted.order.conditions.last.conjunction_connection).to eq(:or)
      expect(adapted.order.conditions.last.contract.symbol).to eq("GE")
      expect(adapted.order.conditions.last.contract.sec_type).to eq(:stock)
      expect(adapted.order_state.init_margin_change).to eq(100.to_d)
      expect(adapted.order_state.commission).to eq(1.25.to_d)
      expect(adapted.order.conditions_cancel_order).to be(true)
      expect(adapted.order.conditions.first).to be_a(IB::PriceCondition)
      expect(adapted.order.conditions.first.price).to eq(123.45.to_d)
    end

    it "adapts completed orders with their contract and final order state" do
      message = ::Protobuf::CompletedOrder.new(
        contract: ::Protobuf::Contract.new(
          conId: 12345, symbol: "AAPL", secType: "STK", exchange: "SMART", currency: "USD"
        ),
        order: ::Protobuf::Order.new(
          orderId: 0, clientId: 0, permId: 999, parentId: 0, action: "BUY", totalQuantity: "1",
          orderType: "LMT", lmtPrice: 8.5, tif: "DAY", account: "DU1", transmit: false
        ),
        orderState: ::Protobuf::OrderState.new(
          status: "Filled", completedStatus: "Filled Size: 1",
          completedTime: "20261228 08:29:19 Africa/Abidjan", averagePrice: 8.5,
          commissionAndFees: 0.5, commissionAndFeesCurrency: "USD"
        )
      )

      adapted = described_class.wrap(101, message)

      expect(adapted).to be_a(IB::Messages::Incoming::CompletedOrder)
      expect(adapted.local_id).to be_nil
      expect(adapted.perm_id).to eq(999)
      expect(adapted.status).to eq("Filled")
      expect(adapted.order).to be_a(IB::Order)
      expect(adapted.order.order_states.map(&:status)).to eq(["Filled"])
      expect(adapted.order_state.completed_status).to eq("Filled Size: 1")
      expect(adapted.order_state.completed_time).to eq("20261228 08:29:19 Africa/Abidjan")
      expect(adapted.contract).to be_a(IB::Stock)
      expect(adapted.contract.symbol).to eq("AAPL")
    end

    it "builds an empty completed order without requiring absent fields" do
      adapted = described_class.wrap(101, ::Protobuf::CompletedOrder.new)

      expect(adapted.order).to be_a(IB::Order)
      expect(adapted.order_state).to be_a(IB::OrderState)
      expect(adapted.contract).to be_nil
    end
  end

  describe IB::Protobuf::Requests do
    let(:request_data) do
      { request_id: 42, local_id: 42, log_level: 1, contract: IB::Stock.new(symbol: "WFC"),
        order: IB::Order.new(action: :buy, total_quantity: 1) }
    end

    it "maps every request name to a wire id and a protobuf class" do
      described_class::CLASS_NAMES.each do |name, class_name|
        expect(IB::Protobuf::MessageIds::OUTGOING).to have_key(name)
        expect(::Protobuf.const_get(class_name)).to respond_to(:decode)
      end
    end

    it "serializes every mapped request" do
      missing = described_class::CLASS_NAMES.each_key.reject do |name|
        begin
          described_class.fields(name, request_data)
          true
        rescue IB::TransmissionError
          false
        end
      end

      expect(missing).to be_empty
    end

    it "names the protobuf request of every outgoing message" do
      expect(IB::Protobuf::MessageIds::OUTGOING.values).to include(*IB::Messages::Outgoing::Classes.keys)
    end

    it "omits an unspecified account-update model code" do
      request = described_class.build(:request_account_updates_multi, request_id: 42)

      expect(request.to_h).to eq(reqId: 42, account: "ALL", ledgerAndNLV: false)
    end

    it "preserves an explicit account-update model code" do
      request = described_class.build(:request_account_updates_multi, request_id: 42, model_code: "Core")

      expect(request.to_h).to include(modelCode: "Core")
    end

    it "requests completed orders for this API client only when requested" do
      expect(described_class.build(:request_completed_orders).apiOnly).to be(false)
      expect(described_class.build(:request_completed_orders, api_only: true).apiOnly).to be(true)
    end

    it "converts symbolic market data types to protocol numbers" do
      request = described_class.build(:request_market_data_type, market_data_type: :delayed)

      expect(request.marketDataType).to eq(3)
    end

    it "preserves numeric market data types" do
      request = described_class.build(:request_market_data_type, market_data_type: 4)

      expect(request.marketDataType).to eq(4)
    end

    it "omits an unspecified generic tick list" do
      request = described_class.build(:request_market_data, contract: IB::Stock.new(symbol: "WFC"))

      expect(request.to_h).not_to have_key(:genericTickList)
    end

    it "serializes a provided generic tick list" do
      request = described_class.build(:request_market_data, contract: IB::Stock.new(symbol: "WFC"), tick_list: [100, 101])

      expect(request.genericTickList).to eq("100,101")
    end

    it "includes the cancellation object when cancelling an order" do
      request = described_class.build(:cancel_order, local_id: 42)

      expect(request.orderId).to eq(42)
      expect(request.orderCancel).to be_a(::Protobuf::OrderCancel)
      expect(request.to_proto).not_to eq(::Protobuf::CancelOrderRequest.new(orderId: 42).to_proto)
    end

    it "never repeats a request id, as ticks are matched by it" do
      connection = IB::Connection.allocate
      allow(IB::Connection).to receive(:current).and_return(connection)
      ids = Array.new(3) do
        described_class.build(:request_market_data, contract: IB::Stock.new(symbol: "WFC")).reqId
      end

      expect(ids.uniq).to eq(ids)
    end
  end

  describe IB::Protobuf::Models do
    it "maps every order field to its declared protobuf type" do
      order = IB::Order.new(action: :buy, total_quantity: 100, order_type: :limit,
        hedge_param: [], discretionary_amount: 0.1,
        use_price_management_algo: true, include_early: true,
        conditions_include_early: true, soft_dollar_tier_name: "tier",
        soft_dollar_tier_value: "value")

      message = described_class.order(order)

      expect(message.hedgeParam).to eq("")
      expect(message.discretionaryAmt).to eq(0.1)
      expect(message.usePriceMgmtAlgo).to eq(1)
      expect(message.includeEarly).to be(true)
      expect(message.conditionsIncludeEarly).to be(true)
      expect(message.softDollarTier.to_h).to eq(name: "tier", value: "value")
      expect { ::Protobuf::Order.decode(message.to_proto) }.not_to raise_error
    end

    it "sends the expiry in the yyyyMM / yyyyMMdd form TWS expects" do
      expiries = [Date.new(2027, 1, 15), Time.new(2027, 1, 15), "2027-01-15", "20270115", "202701"]
      values = expiries.map do |expiry|
        described_class.contract(IB::Option.new(symbol: "WFC", sec_type: "OPT", expiry: expiry))
                        .lastTradeDateOrContractMonth
      end

      expect(values).to eq(["20270115", "20270115", "20270115", "20270115", "202701"])
    end

    it "serializes algo strategies, parameters, and condition flags" do
      order = IB::Adaptive.order(
        action: :buy, size: 100, price: 10, tif: :day,
        algo_params: { adaptivePriority: "Patient" },
        algo_id: "adaptive-id", conditions_cancel_order: true,
        conditions_ignore_rth: true
      )

      message = described_class.order(order)

      expect(message.algoStrategy).to eq("Adaptive")
      expect(message.algoParams.to_h).to eq("adaptivePriority" => "Patient")
      expect(message.algoId).to eq("adaptive-id")
      expect(message.conditionsCancelOrder).to be(true)
      expect(message.conditionsIgnoreRth).to be(true)
    end

    it "serializes every supported order condition with official conjunction and field semantics" do
      contract = IB::Contract.new(con_id: 498843743, exchange: "SMART", sec_type: :stock,
                                  symbol: "GE", primary_exchange: "NYSE")
      conditions = [
        IB::PriceCondition.new(contract: contract, price: 12.34, operator: ">=", trigger_method: :last),
        IB::TimeCondition.new(time: "20261231 23:59:59 UTC", operator: ">=", conjunction_connection: :or),
        IB::MarginCondition.new(percent: 45, operator: "<="),
        IB::ExecutionCondition.new(contract: contract),
        IB::VolumeCondition.new(contract: contract, volume: 1000, operator: ">="),
        IB::PercentChangeCondition.new(contract: contract, percent_change: 5.5, operator: ">=")
      ]

      serialized = described_class.conditions(conditions)

      expect(serialized.map { |condition| condition[:type] }).to eq([1, 3, 4, 5, 6, 7])
      expect(serialized[0]).to include(price: 12.34, conId: 498843743, exchange: "SMART", triggerMethod: 2, isMore: true, isConjunctionConnection: true)
      expect(serialized[1][:time]).to eq("20261231 23:59:59 UTC")
      expect(serialized[1][:isConjunctionConnection]).to be(false)
      expect(serialized[2][:percent]).to eq(45)
      expect(serialized[2][:isMore]).to be(false)
      expect(serialized[3]).to include(exchange: "NYSE", symbol: "GE", secType: "STK", isConjunctionConnection: true)
      expect(serialized[3]).not_to have_key(:conId)
      expect(serialized[3]).not_to have_key(:isMore)
      expect(serialized[4][:volume]).to eq(1000)
      expect(serialized[5][:changePercent]).to eq(5.5)
    end

    it "normalizes condition operators, fractional values, and time objects" do
      time = Time.utc(2026, 12, 31, 23, 59, 59)
      conditions = [
        IB::PriceCondition.new(price: 1.25, operator: "<=", conjunction_connection: :and),
        IB::TimeCondition.new(time: time, operator: 0),
        IB::MarginCondition.new(percent: 45, operator: :<=),
        IB::PercentChangeCondition.new(percent_change: 5.5, operator: 1)
      ]

      serialized = described_class.conditions(conditions)

      expect(serialized[0]).to include(isMore: false, price: 1.25, isConjunctionConnection: true)
      expect(serialized[1][:isMore]).to be(false)
      expect(serialized[1][:time]).to eq("20261231 23:59:59")
      expect(serialized[2]).to include(isMore: false, percent: 45)
      expect(serialized[3][:isMore]).to be(true)
      expect(serialized[3][:changePercent]).to eq(5.5)
      expect { described_class.conditions([IB::MarginCondition.new(percent: 45.5)]) }
        .to raise_error(ArgumentError, /percent must be an integer/)
    end

    it "serializes the newer order fields with their official types" do
      order = IB::Order.new(action: :buy, total_quantity: 100, order_type: :limit,
        hedge_param: 0.5, use_price_management_algo: true,
        include_early: true, conditions_include_early: true)

      message = described_class.order(order)

      expect(message.hedgeParam).to eq("0.5")
      expect(message.usePriceMgmtAlgo).to eq(1)
      expect(message.includeEarly).to be(true)
      expect(message.conditionsIncludeEarly).to be(true)
    end

    it "serializes Pegged-to-Stock as PEG STK" do
      order = IB::Pegged2Stock.order(action: :buy, size: 100, delta: 0.5, starting_price: 1.0)

      expect(described_class.order(order).orderType).to eq("PEG STK")
    end

    it "preserves the supplied volatility type" do
      order = IB::Order.new(action: :buy, total_quantity: 100, order_type: :volatility,
                            volatility: 25, volatility_type: 1, aux_price: 0.1)

      message = described_class.order(order)

      expect(message.orderType).to eq("VOL")
      expect(message.volatilityType).to eq(1)
      expect(message.volatility).to eq(25.0)
      expect(described_class.order(IB::Order.new(order.attributes.merge(volatility_type: :annual))).volatilityType).to eq(2)
      expect(described_class.order(IB::Order.new(order.attributes.merge(volatility_type: :daily))).volatilityType).to eq(1)
    end

    it "fabricates conditions without truncating fractional values" do
      contract = IB::Stock.new(con_id: 498843743, symbol: "GE", exchange: "SMART", currency: "USD")

      expect(IB::PriceCondition.fabricate(contract, ">=", 12.75).price).to eq(12.75)
      expect(IB::PercentChangeCondition.fabricate(contract, "<=", "5.5%").percent_change).to eq(5.5)
    end

    it "serializes pegged, scale, delta-neutral, and soft-dollar fields" do
      order = IB::Pegged2Benchmark.order(action: :buy, size: 100, tif: :day,
        starting_price: 1.25, reference_contract_id: 498843743,
        pegged_change_amount: 0.10, is_pegged_change_amount_decrease: true,
        reference_change_amount: 0.25, reference_exchange_id: "NYSE",
        scale_init_level_size: 10, scale_subs_level_size: 5,
        scale_price_increment: 0.25, scale_price_adjust_value: 0.5,
        scale_price_adjust_interval: 2, scale_profit_offset: 1.0,
        scale_auto_reset: true, scale_init_position: 1,
        scale_init_fill_qty: 2, scale_random_percent: false,
        delta_neutral_order_type: "NONE", delta_neutral_con_id: 123,
        delta_neutral_settling_firm: "FIRM", delta_neutral_clearing_account: "CLEAR",
        delta_neutral_clearing_intent: "IB",
        soft_dollar_tier_name: "tier", soft_dollar_tier_value: "value")

      message = described_class.order(order)
      decoded = ::Protobuf::Order.decode(message.to_proto)

      expect(decoded.startingPrice).to eq(1.25)
      expect(decoded.referenceContractId).to eq(498_843_743)
      expect(decoded.peggedChangeAmount).to eq(0.10)
      expect(decoded.isPeggedChangeAmountDecrease).to be(true)
      expect(decoded.referenceChangeAmount).to eq(0.25)
      expect(decoded.referenceExchangeId).to eq("NYSE")
      expect(decoded.scaleInitLevelSize).to eq(10)
      expect(decoded.scaleSubsLevelSize).to eq(5)
      expect(decoded.scalePriceIncrement).to eq(0.25)
      expect(decoded.scalePriceAdjustValue).to eq(0.5)
      expect(decoded.scalePriceAdjustInterval).to eq(2)
      expect(decoded.scaleProfitOffset).to eq(1.0)
      expect(decoded.scaleAutoReset).to be(true)
      expect(decoded.scaleInitPosition).to eq(1)
      expect(decoded.scaleInitFillQty).to eq(2)
      expect(decoded.deltaNeutralSettlingFirm).to eq("FIRM")
      expect(decoded.deltaNeutralClearingAccount).to eq("CLEAR")
      expect(decoded.deltaNeutralClearingIntent).to eq("IB")
      expect(decoded.softDollarTier.to_h).to eq(name: "tier", value: "value")
    end

    it "converts existing project models to official field values" do
      contract = IB::Stock.new(symbol: "GE", exchange: "SMART", currency: "USD")
      order = IB::Order.new(local_id: 42, client_id: 7, side: :buy, total_quantity: 1, order_type: :market, tif: :day)

      protobuf_contract = described_class.contract(contract)
      expect(protobuf_contract.secType).to eq("STK")
      expect(protobuf_contract.conId).to eq(0)
      expect(protobuf_contract.strike).to eq(0)
      expect(protobuf_contract.to_h).not_to have_key(:conId)
      expect(protobuf_contract.to_h).not_to have_key(:strike)
      expect(protobuf_contract.to_h).not_to have_key(:includeExpired)
      expect(::Protobuf::Contract.decode(protobuf_contract.to_proto).to_h)
        .to eq(protobuf_contract.to_h)

      message = described_class.order(order)
      expect(message.orderId).to eq(42)
      expect(message.action).to eq("BUY")
      expect(message.orderType).to eq("MKT")
      expect(message.tif).to eq("DAY")
      expect(message.to_h).not_to have_key(:continuousUpdate)
      expect(message.to_h).not_to have_key(:origin)
      expect(message.to_h).to include(transmit: true)
      expect(message.to_h).not_to have_key(:exemptCode)
      expect(message.to_h).not_to have_key(:usePriceMgmtAlgo)
      expect(message.to_h).not_to have_key(:referenceContractId)
      expect(message.to_h).not_to have_key(:peggedChangeAmount)
      expect(message.to_h).not_to have_key(:referenceChangeAmount)
      expect(::Protobuf::Order.decode(message.to_proto).to_h).to eq(message.to_h)
    end
  end

  describe IB::Protobuf::Client do
    let(:socket) do
      response = "228\0123456789\0"
      Class.new do
        attr_reader :written

        def initialize(response)
          @response = StringIO.new([response.bytesize].pack("N") + response)
          @written = "".b
        end

        def write(data)
          @written << data
        end

        def read(length)
          @response.read(length)
        end

        def close; end
      end.new(response)
    end

    it "performs the initial handshake and sends protobuf StartApi" do
      client = described_class.new(client_id: 7, socket: socket)

      expect(client.server_version).to eq(228)
      expect(socket.written.byteslice(0, 4)).to eq("API\0".b)
      start_api = IB::Protobuf::Frame.decode(socket.written.byteslice(17..), server_version: 228)
      expect(start_api.message_id).to eq(71)
      expect(::Protobuf::StartApiRequest.decode(start_api.payload).clientId).to eq(7)
    end

    it "uses the official cancel request types" do
      client = described_class.new(connect: false, socket: socket)
      client.instance_variable_set(:@server_version, 228)
      client.cancel_contract_data(3)
      client.cancel_market_data(4)
      client.cancel_order(42)

      frames = IB::Protobuf::StreamParser.new(228).append(socket.written)
      expect(frames.map(&:message_id)).to eq([106, 2, 4])
      expect(::Protobuf::CancelContractData.decode(frames[0].payload).reqId).to eq(3)
      expect(::Protobuf::CancelMarketData.decode(frames[1].payload).reqId).to eq(4)
      expect(::Protobuf::CancelOrderRequest.decode(frames[2].payload).orderId).to eq(42)
    end
  end
end
