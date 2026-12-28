# frozen_string_literal: true

module IB
  module Protobuf
    module MessageAdapter
      module_function

      def wrap(id, message)
        klass = IB::Messages::Incoming::Classes[id]
        raise IB::TransmissionError, "No incoming message class for id #{id}" unless klass

        klass.new(attributes_for(id, message))
      end

      def attributes_for(id, message)
        case id
        when 1 then tick_price(message)
        when 2 then { ticker_id: message.reqId, tick_type: message.tickType, size: message.size.to_i }
        when 3 then order_status(message)
        when 4 then alert(message)
        when 5 then open_order(message)
        when 6 then { account_value: { key: message.key.to_sym, value: message.value, currency: message.currency }, account: message.accountName }
        when 7 then portfolio_value(message)
        when 8 then { time_stamp: message.timeStamp }
        when 9 then { local_id: message.orderId }
        when 10, 18 then contract_data(message)
        when 11 then execution_data(message)
        when 12, 13 then market_depth(message, id)
        when 14 then { request_id: message.newsMsgId, type: message.newsMsgType, text: message.newsMessage, exchange: message.originatingExch }
        when 15 then { accounts_list: message.accountsList }
        when 16 then { type: message.faDataType, xml: message.xml }
        when 17 then historical_data(message)
        when 19 then { xml: REXML::Document.new(message.xml) }
        when 20 then scanner_data(message)
        when 21 then tick_option_computation(message)
        when 45, 46 then { ticker_id: message.reqId, tick_type: message.tickType, value: message.value }
        when 49 then { time: message.currentTime }
        when 50 then real_time_bar(message)
        when 52 then { request_id: message.reqId }
        when 53 then {}
        when 54 then { account_name: message.accountName }
        when 55 then { request_id: message.reqId }
        when 57 then { ticker_id: message.reqId }
        when 58 then { request_id: message.reqId, market_data_type: message.marketDataType }
        when 59 then commission_report(message)
        when 61 then position(message)
        when 62 then {}
        when 63 then account_summary(message)
        when 64 then {}
        when 71 then position_multi(message)
        when 72 then {}
        when 73 then account_update_multi(message)
        when 74 then {}
        when 75 then option_chain(message)
        when 76 then { request_id: message.reqId }
        when 80 then market_depth_exchanges(message)
        when 81 then tick_req_params(message)
        when 88 then head_timestamp(message)
        when 89 then histogram_data(message)
        when 90 then historical_data_update(message)
        when 99 then tick_by_tick(message)
        when 101 then completed_order(message)
        when 108 then historical_data_end(message)
        when 109 then { time: message.currentTimeInMillis }
        else message.to_h.transform_keys(&:to_sym)
        end
      end

      def tick_price(message)
        {
          ticker_id: message.reqId,
          tick_type: message.tickType,
          price: message.price.to_d,
          size: message.size.to_i,
          can_auto_execute: (message.attrMask & 1) != 0
        }
      end

      def alert(message)
        {
          error_id: message.id,
          code: message.errorCode,
          message: message.errorMsg,
          advanced_order_reject_json: message.advancedOrderRejectJson,
          error_time: message.errorTime,
          version: 2
        }
      end

      def contract_fields(message)
        contract = message.is_a?(::Protobuf::Contract) ? message : message.contract
        return {} unless contract
        {
          con_id: contract.conId,
          symbol: contract.symbol,
          sec_type: contract.secType,
          expiry: contract.lastTradeDateOrContractMonth.to_s.split(' ').first,
          last_trading_day: contract.lastTradeDate.to_s.split(' ').first,
          strike: contract.strike.to_d,
          right: contract.right,
          multiplier: contract.multiplier.to_d,
          exchange: contract.exchange,
          primary_exchange: contract.primaryExch,
          currency: contract.currency,
          local_symbol: contract.localSymbol,
          trading_class: contract.tradingClass,
          sec_id_type: contract.secIdType,
          sec_id: contract.secId,
          include_expired: contract.includeExpired,
          legs_description: contract.comboLegsDescrip,
          combo_legs: contract.comboLegs.map { |leg| combo_leg(leg) },
          underlying: delta_neutral(contract.deltaNeutralContract)
        }.compact
      end

      def contract_data(message)
        {
          request_id: message.reqId,
          contract: contract_fields(message),
          contract_detail: contract_details(message.contractDetails)
        }
      end

      def combo_leg(leg)
        {
          con_id: leg.conId,
          ratio: leg.ratio,
          action: leg.action,
          exchange: leg.exchange,
          open_close: leg.openClose,
          short_sale_slot: leg.shortSalesSlot,
          designated_location: leg.designatedLocation,
          exempt_code: leg.exemptCode,
          per_leg_price: leg.perLegPrice.to_d
        }
      end

      def delta_neutral(contract)
        return {} unless contract

        { con_id: contract.conId, delta: contract.delta.to_d, price: contract.price.to_d }
      end

      def contract_details(details)
        return {} unless details

        {
          market_name: details.marketName,
          min_tick: details.minTick.to_d,
          order_types: details.orderTypes,
          valid_exchanges: details.validExchanges,
          price_magnifier: details.priceMagnifier,
          under_con_id: details.underConId,
          long_name: details.longName,
          contract_month: details.contractMonth,
          industry: details.industry,
          category: details.category,
          subcategory: details.subcategory,
          time_zone: details.timeZoneId,
          trading_hours: details.tradingHours,
          liquid_hours: details.liquidHours,
          ev_rule: details.evRule,
          ev_multipler: details.evMultiplier.to_d,
          sec_id_list: details.secIdList.to_h,
          agg_group: details.aggGroup,
          under_symbol: details.underSymbol,
          under_sec_type: details.underSecType,
          market_rule_ids: details.marketRuleIds,
          real_expiration_date: details.realExpirationDate,
          stock_type: details.stockType,
          min_size: details.minSize,
          size_increment: details.sizeIncrement,
          suggested_size_increment: details.suggestedSizeIncrement
        }
      end

      def order_status(message)
        {
          order_state: {
            local_id: message.orderId,
            status: message.status,
            filled: message.filled.to_d,
            remaining: message.remaining.to_d,
            average_fill_price: message.avgFillPrice.to_d,
            perm_id: message.permId,
            parent_id: message.parentId,
            last_fill_price: message.lastFillPrice.to_d,
            client_id: message.clientId,
            why_held: message.whyHeld,
            market_cap_price: message.mktCapPrice.to_d
          }
        }
      end

      def open_order(message)
        order = message.order
        state = message.orderState
        return {} unless order && state

        order_state = {
          local_id: message.orderId,
          perm_id: order.permId,
          parent_id: order.parentId,
          client_id: order.clientId,
          status: state.completedStatus.presence || state.status,
          warning_text: state.warningText,
          average_price: state.averagePrice.to_d,
          price: state.currentPrice.to_d,
          init_margin_before: state.initMarginBefore.to_d,
          maint_margin_before: state.maintMarginBefore.to_d,
          equity_with_loan_before: state.equityWithLoanBefore.to_d,
          init_margin_change: state.initMarginChange.to_d,
          maint_margin_change: state.maintMarginChange.to_d,
          equity_with_loan_change: state.equityWithLoanChange.to_d,
          init_margin_after: state.initMarginAfter.to_d,
          maint_margin_after: state.maintMarginAfter.to_d,
          equity_with_loan_after: state.equityWithLoanAfter.to_d,
          commission: state.commissionAndFees.to_d,
          min_commission: state.minCommissionAndFees.to_d,
          max_commission: state.maxCommissionAndFees.to_d,
          commission_currency: state.commissionAndFeesCurrency
        }

        adapted_order = Models.from_order(order)
        adapted_order.conditions = order.conditions.filter_map { |condition| build_order_condition(condition) }
        adapted_order.conditions_cancel_order = order.conditionsCancelOrder
        adapted_order.conditions_ignore_rth = order.conditionsIgnoreRth
        adapted_order.discretionary_amount = order.discretionaryAmt.to_d
        adapted_order.order_states.push(IB::OrderState.new(order_state))

        {
          order: adapted_order.attributes.merge(conditions: adapted_order.conditions),
          contract: contract_fields(message),
          order_state: order_state
        }
      end

      def completed_order(message)
        order = message.order
        state = message.orderState
        return {} unless order && state

        fields = order.to_h
        local_id = fields[:orderId]&.positive? ? fields[:orderId] : nil
        order_state = {
          local_id: local_id,
          perm_id: fields[:permId],
          parent_id: fields[:parentId],
          client_id: fields[:clientId],
          status: state.status.presence,
          completed_status: state.completedStatus.presence,
          completed_time: state.completedTime.presence,
          warning_text: state.warningText,
          average_price: state.averagePrice.to_d,
          price: state.currentPrice.to_d,
          init_margin_before: state.initMarginBefore.to_d,
          maint_margin_before: state.maintMarginBefore.to_d,
          equity_with_loan_before: state.equityWithLoanBefore.to_d,
          init_margin_change: state.initMarginChange.to_d,
          maint_margin_change: state.maintMarginChange.to_d,
          equity_with_loan_change: state.equityWithLoanChange.to_d,
          init_margin_after: state.initMarginAfter.to_d,
          maint_margin_after: state.maintMarginAfter.to_d,
          equity_with_loan_after: state.equityWithLoanAfter.to_d,
          commission: state.commissionAndFees.to_d,
          min_commission: state.minCommissionAndFees.to_d,
          max_commission: state.maxCommissionAndFees.to_d,
          commission_currency: state.commissionAndFeesCurrency
        }

        adapted_order = Models.from_order(order)
        adapted_order.local_id = local_id
        adapted_order.perm_id = fields[:permId]
        adapted_order.parent_id = fields[:parentId]
        adapted_order.client_id = fields[:clientId]
        adapted_order.conditions = order.conditions.map { |condition| build_order_condition(condition) }
        adapted_order.conditions_cancel_order = order.conditionsCancelOrder
        adapted_order.order_states.push(IB::OrderState.new(order_state))

        {
          order: adapted_order.attributes.merge(conditions: adapted_order.conditions),
          contract: contract_fields(message),
          order_state: order_state
        }
      end

      def build_order_condition(condition)
        conjunction = condition.isConjunctionConnection ? :and : :or
        common = {
          conjunction_connection: conjunction,
          operator: condition.isMore ? ">=" : "<="
        }
        common.delete(:operator) if condition.type == 5
        contract = build_condition_contract(condition)
        case condition.type
        when 1 then IB::PriceCondition.new(common.merge(price: decimal_or_nil(condition, :price), trigger_method: condition.triggerMethod, contract: contract))
        when 3 then IB::TimeCondition.new(common.merge(time: condition.time))
        when 4 then IB::MarginCondition.new(common.merge(percent: condition.percent))
        when 5 then IB::ExecutionCondition.new(common.merge(contract: contract))
        when 6 then IB::VolumeCondition.new(common.merge(volume: condition.volume, contract: contract))
        when 7 then IB::PercentChangeCondition.new(common.merge(percent_change: decimal_or_nil(condition, :changePercent), contract: contract))
        else nil
        end
      end

      def decimal_or_nil(condition, field)
        return unless condition.to_h.key?(field)

        value = condition.public_send(field)
        value.to_d unless IB::Protobuf::UNSET_VALUES.include?(value)
      end

      def build_condition_contract(condition)
        attributes = {
          con_id: condition.conId,
          exchange: condition.exchange,
          symbol: condition.symbol,
          sec_type: condition.secType
        }.reject { |_, value| value.nil? || value.to_s.empty? }
        attributes.delete(:sec_type) if condition.type == 1
        IB::Contract.new(attributes)
      end

      def order_condition(condition)
        {
          conjunction_connection: condition.isConjunctionConnection ? :and : :or,
          operator: condition.isMore ? ">=" : "<=",
          percent: condition.percent,
          percent_change: condition.changePercent.to_d,
          price: condition.price.to_d,
          trigger_method: condition.triggerMethod,
          time: condition.time,
          volume: condition.volume
        }
      end

      def portfolio_value(message)
        return {} unless message.contract

        {
          contract: contract_fields(message.contract),
          portfolio_value: {
            position: message.position.to_d,
            market_price: message.marketPrice.to_d,
            market_value: message.marketValue.to_d,
            average_cost: message.averageCost.to_d,
            unrealized_pnl: message.unrealizedPNL.to_d,
            realized_pnl: message.realizedPNL.to_d
          },
          account: message.accountName
        }
      end

      def execution_data(message)
        execution = message.execution
        contract = message.contract
        return {} unless execution

        {
          request_id: message.reqId,
          execution: {
            local_id: execution.orderId,
            exec_id: execution.execId,
            time: execution.time,
            account_name: execution.acctNumber,
            exchange: execution.exchange,
            side: execution.side,
            quantity: execution.shares.to_d,
            price: execution.price.to_d,
            perm_id: execution.permId,
            client_id: execution.clientId,
            liquidation: execution.isLiquidation,
            cumulative_quantity: execution.cumQty.to_d,
            average_price: execution.avgPrice.to_d,
            order_ref: execution.orderRef,
            ev_rule: execution.evRule,
            ev_multiplier: execution.evMultiplier.to_d,
            model_code: execution.modelCode,
            last_liquidity: execution.lastLiquidity
          },
          contract: contract_fields(contract)
        }
      end

      def market_depth(message, id)
        data = message.marketDepthData
        return { request_id: message.reqId } unless data

        {
          request_id: message.reqId,
          position: data.position,
          operation: data.operation,
          side: data.side,
          price: data.price.to_d,
          size: data.size.to_i,
          market_maker: data.marketMaker
        }.compact
      end

      def historical_data(message)
        {
          request_id: message.reqId,
          results: message.historicalDataBars.map { |bar| bar_attributes(bar) },
          count: message.historicalDataBars.size
        }
      end

      def bar_time(value)
        return nil if value.nil? || value.to_s.strip.empty?

        seconds = Time.at(value.to_i)
        # a date-string rather than an epoch offset (formatDate 1)
        seconds.year == 1970 ? Date.parse(value.to_s) : seconds
      end

      def bar_attributes(bar)
        {
          time: bar_time(bar.date),
          open: bar.open.to_d,
          high: bar.high.to_d,
          low: bar.low.to_d,
          close: bar.close.to_d,
          volume: bar.volume.to_i,
          wap: bar.WAP.to_d,
          trades: bar.barCount
        }
      end

      def historical_data_end(message)
        {
          request_id: message.reqId,
          start_date: message.startDateStr,
          end_date: message.endDateStr
        }
      end

      def real_time_bar(message)
        {
          request_id: message.reqId,
          bar: {
            time: bar_time(message.time),
            open: message.open.to_d,
            high: message.high.to_d,
            low: message.low.to_d,
            close: message.close.to_d,
            volume: message.volume.to_i,
            wap: message.WAP.to_d,
            trades: message.count
          }
        }
      end

      def historical_data_update(message)
        return { request_id: message.reqId, count: 0, bar: {} } unless message.historicalDataBar

        {
          request_id: message.reqId,
          count: 1,
          bar: bar_attributes(message.historicalDataBar)
        }
      end

      def commission_report(message)
        {
          exec_id: message.execId,
          commission: message.commissionAndFees.to_d,
          currency: message.currency,
          realized_pnl: message.realizedPNL.to_d,
          yield: message.bondYield.to_d,
          yield_redemption_date: message.yieldRedemptionDate
        }
      end

      def position(message)
        return {} unless message.contract

        {
          account: message.account,
          contract: contract_fields(message.contract),
          position: message.position.to_d,
          price: message.avgCost.to_d
        }
      end

      def account_summary(message)
        {
          request_id: message.reqId,
          account: message.account,
          account_value: {
            key: message.tag.to_sym,
            value: message.value,
            currency: message.currency
          }
        }
      end

      def position_multi(message)
        return {} unless message.contract

        {
          request_id: message.reqId,
          account: message.account,
          contract: contract_fields(message.contract),
          position: message.position.to_d,
          average_cost: message.avgCost.to_d,
          model_code: message.modelCode
        }
      end

      def account_update_multi(message)
        {
          request_id: message.reqId,
          account: message.account,
          model: message.modelCode,
          key: message.key,
          value: message.value.to_d,
          currency: message.currency
        }
      end

      def option_chain(message)
        {
          request_id: message.reqId,
          exchange: message.exchange,
          con_id: message.underlyingConId,
          trading_class: message.tradingClass,
          multiplier: message.multiplier.to_i,
          expirations: message.expirations.map { |expiration| Date.parse(expiration) },
          strikes: message.strikes.map(&:to_d)
        }
      end

      def market_depth_exchanges(message)
        {
          depth_markets: message.depthMarketDataDescriptions.map do |item|
            { exchange: item.exchange, trading_hours: item.tradingHours, is_primary_exchange: item.isPrimaryExchange }
          end
        }
      end

      def tick_req_params(message)
        {
          ticker_id: message.reqId,
          min_tick: message.minTick.to_d,
          exchange: message.bboExchange,
          snapshot_permissions: message.snapshotPermissions
        }
      end

      def head_timestamp(message)
        { request_id: message.reqId, date: message.headTimestamp }
      end

      def histogram_data(message)
        {
          request_id: message.reqId,
          number_of_points: message.histogramDataEntries.size,
          items: message.histogramDataEntries.map { |item| { price: item.price.to_d, size: item.size.to_i } }
        }
      end

      def tick_option_computation(message)
        {
          ticker_id: message.reqId,
          tick_type: message.tickType,
          tick_attribute: message.tickAttrib,
          implied_volatility: computed(message.impliedVol, -1),
          delta: computed(message.delta, -2),
          option_price: computed(message.optPrice, -1),
          pv_dividend: computed(message.pvDividend, -1),
          gamma: computed(message.gamma, -2),
          vega: computed(message.vega, -2),
          theta: computed(message.theta, -2),
          under_price: computed(message.undPrice, -1)
        }
      end

      # TickOptionComputation reports -1 / -2 and below for values it did not compute.
      # The text decoder discarded those through its decimal_limit_1 / decimal_limit_2
      # field types (Support#read_decimal_limit_1), which the protobuf fields bypass.
      def computed(value, limit)
        value = value.to_d
        value <= limit ? nil : value
      end

      def scanner_data(message)
        {
          request_id: message.reqId,
          count: message.scannerDataElement.size,
          results: message.scannerDataElement.map { |element| scanner_element(element) }
        }
      end

      # a scan result carries a plain contract plus the values the scan_code ranked by
      def scanner_element(element)
        {
          rank: element.rank,
          contract: contract_fields(element.contract).merge(contract_detail: { market_name: element.marketName }),
          distance: element.distance,
          benchmark: element.benchmark,
          projection: element.projection,
          legs: element.comboKey
        }
      end

      def tick_by_tick(message)
        data = message.historicalTickLast || message.historicalTickBidAsk || message.historicalTickMidPoint
        {
          ticker_id: message.reqId,
          tick_type: message.tickType,
          time: data&.time,
          data: data ? data.to_h.transform_keys(&:to_sym) : {}
        }
      end
    end
  end
end
