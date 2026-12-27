require_relative 'spec_helper'

RSpec.describe 'generic outgoing requests' do
  def expect_wire_fields(message, fields)
    expect(message.preprocess).to eq(fields)
    expect(message.to_s).to eq(fields.join('-'))
  end

  describe IB::Messages::Outgoing::RequestOpenOrders do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [5, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestAllOpenOrders do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [16, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestAutoOpenOrders do
    it 'encodes auto_bind as a boolean' do
      expect_wire_fields(described_class.new(auto_bind: true), [15, 1, 1])
      expect_wire_fields(described_class.new(auto_bind: false), [15, 1, 0])
    end
  end

  describe IB::Messages::Outgoing::RequestScannerParameters do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [24, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestNewsArticle do
    it 'sends all article fields after its request ID' do
      message = described_class.new(
        request_id: 11,
        provider_code: 'BRF',
        article_id: 'article-1',
        options: 'tag=value'
      )

      expect_wire_fields(message, [84, 1, 11, 'BRF', 'article-1', 'tag=value'])
    end
  end

  describe IB::Messages::Outgoing::RequestNewsProviders do
    it 'sends its message ID and version' do
      expect_wire_fields(described_class.new, [85, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestHistoricalNews do
    it 'sends the historical-news filters' do
      message = described_class.new(
        request_id: 12,
        con_id: 265598,
        provider_code: 'BRF',
        start: '20260101',
        total_results: 10,
        options: ''
      )

      expect_wire_fields(message, [86, 1, 12, 265598, 'BRF', '20260101', 10, ''])
    end
  end

  describe IB::Messages::Outgoing::RequestIds do
    it 'uses the requested number and defaults to one' do
      expect_wire_fields(described_class.new(number: 2), [8, 1, 2])
      expect_wire_fields(described_class.new, [8, 1, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestNewsBulletins do
    it 'encodes all_messages as a boolean' do
      expect_wire_fields(described_class.new(all_messages: true), [12, 1, 1])
    end
  end

  describe IB::Messages::Outgoing::SetServerLoglevel do
    it 'sends the requested log level' do
      expect_wire_fields(described_class.new(log_level: 3), [14, 1, 3])
    end
  end

  describe IB::Messages::Outgoing::RequestFA do
    it 'sends the financial-advisor data type' do
      expect_wire_fields(described_class.new(fa_data_type: 1), [18, 1, 1])
    end
  end

  describe IB::Messages::Outgoing::ReplaceFA do
    it 'sends the data type and XML document' do
      message = described_class.new(fa_data_type: 1, xml: '<FA><Groups/></FA>')

      expect_wire_fields(message, [19, 1, 1, '<FA><Groups/></FA>'])
    end
  end

  describe IB::Messages::Outgoing::RequestContractData do
    it 'serializes a long contract after the request ID' do
      contract = stock
      message = described_class.new(request_id: 14, contract: contract)

      expect(message.preprocess).to eq([9, 8, 14] + contract.serialize_long(:sec_id_type))
      expect(message.to_human).to include('RequestContractData')
    end
  end

  describe IB::Messages::Outgoing::RequestOptionChainDefinition do
    it 'omits the zero message version and sends all option-chain filters' do
      message = described_class.new(
        request_id: 15,
        symbol: 'MSFT',
        exchange: 'SMART',
        sec_type: 'STK',
        con_id: 273567
      )

      expect_wire_fields(message, [78, 15, 'MSFT', 'SMART', 'STK', 273567])
    end
  end

  describe IB::Messages::Outgoing::RequestCurrentTime do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [49, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestGlobalCancel do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [58, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestPositions do
    it 'sends only its message ID and version' do
      expect_wire_fields(described_class.new, [61, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestMarketDepthExchanges do
    it 'sends its message ID and version' do
      expect_wire_fields(described_class.new, [82, 1])
    end
  end

  describe IB::Messages::Outgoing::RequestExecutions do
    it 'sends every execution filter' do
      message = described_class.new(
        request_id: 16,
        client_id: 2,
        account: 'DU123',
        time: '20260101-00:00:00',
        symbol: 'MSFT',
        sec_type: 'STK',
        exchange: 'SMART',
        side: 'BUY'
      )

      expect_wire_fields(message, [
        7, 3, 16, 2, 'DU123', '20260101-00:00:00', 'MSFT', 'STK', 'SMART', 'BUY'
      ])
    end
  end

  describe IB::Messages::Outgoing::ExerciseOptions do
    it 'serializes the option contract and exercise parameters' do
      contract = option
      message = described_class.new(
        contract: contract,
        exercise_action: 1,
        exercise_quantity: 2,
        account: 'DU123',
        override: 0
      )

      expect(message.preprocess).to eq([21, 2] + contract.serialize_short + [1, 2, 'DU123', 0])
    end
  end

  describe IB::Messages::Outgoing::RequestMarketDataType do
    it 'converts a symbolic market-data type to its numeric code' do
      expect_wire_fields(described_class.new(market_data_type: :real_time), [59, 1, 1])
    end

    it 'preserves an explicitly numeric market-data type' do
      expect_wire_fields(described_class.new(market_data_type: 4), [59, 1, 4])
    end
  end

  describe IB::Messages::Outgoing::RequestFundamentalData do
    it 'serializes the contract and report type' do
      contract = stock
      message = described_class.new(
        request_id: 17,
        contract: contract,
        report_type: 'ReportSnapshot'
      )

      expect(message.preprocess).to eq(
        [52, 2, 17] + contract.serialize(:primary_exchange) + ['ReportSnapshot', nil]
      )
    end
  end

  describe IB::Messages::Outgoing::RequestHeadTimeStamp do
    it 'omits version zero and sends timestamp-request defaults' do
      contract = stock
      message = described_class.new(request_id: 18, contract: contract)

      expect(message.preprocess).to eq(
        [87, 18] + contract.serialize_short(:primary_exchange, :include_expired) + [1, 'Trades', 2]
      )
    end
  end

  describe IB::Messages::Outgoing::RequestHistogramData do
    it 'omits version zero and sends the histogram time period' do
      contract = stock
      message = described_class.new(
        request_id: 19,
        contract: contract,
        use_rth: 0,
        time_period: '1 D'
      )

      expect(message.preprocess).to eq(
        [88, 19] + contract.serialize_short(:primary_exchange, :include_expired) + [0, '1 D']
      )
    end
  end

  describe IB::Messages::Outgoing::RequestCalculateImpliedVolatility do
    it 'serializes the contract, prices, and optional settings' do
      contract = option
      message = described_class.new(
        request_id: 20,
        contract: contract,
        option_price: 5.25,
        under_price: 500
      )

      expect(message.preprocess).to eq(
        [54, 3, 20] + contract.serialize_short + [5.25, 500, 0, '']
      )
    end
  end

  describe IB::Messages::Outgoing::RequestCalculateOptionPrice do
    it 'serializes the contract, volatility, and underlying price' do
      contract = option
      message = described_class.new(
        request_id: 21,
        contract: contract,
        volatility: 20.5,
        under_price: 500,
        implied_volatility_options_count: 2,
        implied_volatility_options_conditions: 'flag'
      )

      expect(message.preprocess).to eq(
        [55, 3, 21] + contract.serialize_short + [20.5, 500, 2, 'flag']
      )
    end
  end
end
