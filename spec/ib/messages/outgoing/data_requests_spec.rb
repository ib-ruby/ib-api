require_relative 'spec_helper'

RSpec.describe 'specialized data requests' do
  describe IB::Messages::Outgoing::RequestMarketDepth do
    it 'uses the generic message definition loaded by the gem entry point' do
      contract = stock
      message = described_class.new(
        request_id: 31,
        contract: contract,
        num_rows: 5
      )

      expect(message.encode).to eq([
        [10, 5],
        [],
        [31, contract.serialize_supershort, 5, nil]
      ])
      expect(message.preprocess).to eq(
        [10, 5, 31] + contract.serialize_supershort + [5, nil]
      )
    end
  end

  describe IB::Messages::Outgoing::RequestRealTimeBars do
    it 'sends a five-second bar request with an uppercase data type' do
      contract = stock
      message = described_class.new(
        request_id: 32,
        contract: contract,
        data_type: :trades,
        bar_size: 60,
        use_rth: 1
      )

      expect(message.encode).to eq([
        [[50, 3], [], [32]],
        contract.serialize_short(:primary_exchange),
        5,
        'TRADES',
        1,
        ''
      ])
      expect(message.preprocess).to eq(
        [50, 3, 32] + contract.serialize_short(:primary_exchange) + [5, 'TRADES', 1, '']
      )
    end

    it 'accepts a wire-format data type' do
      message = described_class.new(
        request_id: 33,
        contract: stock,
        data_type: 'MIDPOINT',
        use_rth: 0
      )

      expect(message.preprocess).to include('MIDPOINT', 0)
    end

    it 'rejects an unknown data type' do
      message = described_class.new(
        request_id: 34,
        contract: stock,
        data_type: :unknown
      )

      expect { message.encode }.to raise_error(IB::ArgumentError, /data_type/)
    end
  end

  describe IB::Messages::Outgoing::RequestHistoricalData do
    it 'sends the historical request fields in their encoded groups' do
      contract = stock
      message = described_class.new(
        request_id: 35,
        contract: contract,
        what_to_show: :trades,
        bar_size: :min5,
        end_date_time: '20260101 10:00:00',
        duration: '1 D',
        use_rth: 1,
        keep_up_todate: true
      )

      expect(message.encode).to eq([
        [20, 35],
        contract.serialize_long[0..-1],
        '20260101 10:00:00',
        '5 mins',
        '1 D',
        1,
        'TRADES',
        2,
        [],
        true,
        ''
      ])
      expect(message.preprocess).to eq(
        [20, 35] + contract.serialize_long[0..-1] + [
          '20260101 10:00:00', '5 mins', '1 D', 1, 'TRADES', 2, 1, ''
        ]
      )
    end

    it 'accepts a symbolic bar size and preserves an explicit wire-format size' do
      symbolic = described_class.new(
        request_id: 36,
        contract: stock,
        what_to_show: :bid,
        bar_size: :day1
      )
      wire_format = described_class.new(
        request_id: 37,
        contract: stock,
        what_to_show: 'ASK',
        bar_size: '1 hour'
      )

      expect(symbolic.preprocess).to include('1 day', 'BID')
      expect(wire_format.preprocess).to include('1 hour', 'ASK')
    end

    it 'rejects an unknown bar size' do
      message = described_class.new(
        request_id: 38,
        contract: stock,
        what_to_show: :trades,
        bar_size: :fortnight
      )

      expect { message.encode }.to raise_error(IB::ArgumentError, /bar_size/)
    end

    it 'rejects a missing or invalid contract' do
      message = described_class.new(
        request_id: 39,
        what_to_show: :trades,
        bar_size: :min5
      )

      expect { message.encode }.to raise_error(IB::ArgumentError, /contract/)
    end
  end

  describe IB::Messages::Outgoing::RequestScannerSubscription do
    it 'sends all scanner filters in protocol order' do
      message = described_class.new(
        request_id: 40,
        number_of_rows: 10,
        instrument: 'STK',
        location_code: 'STK.US',
        scan_code: 'TOP_PERC_GAIN',
        above_price: 1,
        below_price: 100,
        above_volume: 1000,
        market_cap_above: 1_000_000,
        market_cap_below: 1_000_000_000,
        moody_rating_above: 'A',
        moody_rating_below: 'C',
        sp_rating_above: 'A',
        sp_rating_below: 'C',
        maturity_date_above: '20260101',
        maturity_date_below: '20280101',
        coupon_rate_above: 1,
        coupon_rate_below: 5,
        exclude_convertible: true,
        average_option_volume_above: 100,
        scanner_setting_pairs: 'Annual,true',
        stock_type_filter: 'STOCK'
      )

      expect(message.preprocess).to eq([
        22, 3, 40, 10, 'STK', 'STK.US', 'TOP_PERC_GAIN',
        1, 100, 1000, 1_000_000, 1_000_000_000,
        'A', 'C', 'A', 'C', '20260101', '20280101', 1, 5,
        1, 100, 'Annual,true', 'STOCK'
      ])
    end

    it 'defaults the row count to minus one' do
      message = described_class.new(request_id: 41)

      expect(message.preprocess).to eq([22, 3, 41, -1] + Array.new(20))
    end
  end

  describe IB::Messages::Outgoing::RequestTickByTickData do
    it 'omits the zero version and serializes tick fields' do
      contract = stock
      message = described_class.new(
        request_id: 42,
        contract: contract,
        tick_type: 'Last',
        number_of_ticks: 5,
        ignore_size: true
      )

      expect(message.encode).to eq([
        97,
        [],
        [42, contract.serialize_short(:primary_exchange), 'Last', 5, true]
      ])
      expect(message.preprocess).to eq(
        [97, 42] + contract.serialize_short(:primary_exchange) + ['Last', 5, 1]
      )
    end
  end
end
