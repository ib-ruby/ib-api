require_relative 'spec_helper'

RSpec.describe 'outgoing cancellation messages' do
  {
    IB::Messages::Outgoing::CancelMarketData => [2, 2],
    IB::Messages::Outgoing::CancelOrder => [4, 1],
    IB::Messages::Outgoing::CancelScannerSubscription => [23, 1],
    IB::Messages::Outgoing::CancelHistoricalData => [25, 1],
    IB::Messages::Outgoing::CancelRealTimeBars => [51, 1],
    IB::Messages::Outgoing::CancelFundamentalData => [53, 1],
    IB::Messages::Outgoing::CancelCalculateImpliedVolatility => [56, 1],
    IB::Messages::Outgoing::CancelCalculateOptionPrice => [57, 1],
    IB::Messages::Outgoing::CancelAccountSummary => [63, 1],
  }.each do |message_class, header|
    describe message_class do
      it 'sends its ID and version followed by the request ID' do
        message = described_class.new(id: 1234)

        expect(message.preprocess).to eq(header + [1234])
        expect(message.to_s).to eq((header + [1234]).join('-'))
      end
    end
  end

  describe IB::Messages::Outgoing::CancelNewsBulletins do
    it 'sends its message ID and version' do
      expect(described_class.new.preprocess).to eq([13, 1])
    end
  end

  describe IB::Messages::Outgoing::CancelPositions do
    it 'sends only its message ID and version' do
      expect(described_class.new.preprocess).to eq([64, 1])
    end
  end

  describe IB::Messages::Outgoing::CancelMarketDepth do
    it 'sends the request ID before the smart-depth flag' do
      message = described_class.new(id: 1234, is_smart_depth: true)

      expect(message.preprocess).to eq([11, 1, 1234, 1])
    end
  end

  describe IB::Messages::Outgoing::CancelPositionsMulti do
    it 'sends its default version and request ID' do
      message = described_class.new(request_id: 1234)

      expect(message.preprocess).to eq([75, 1, 1234])
    end
  end

  describe IB::Messages::Outgoing::CancelAccountUpdatesMulti do
    it 'sends the request ID after its ID and default version' do
      message = described_class.new(request_id: 1234)

      expect(message.preprocess).to eq([77, 1, 1234])
    end
  end

  describe IB::Messages::Outgoing::CancelTickByTickData do
    it 'omits the zero version and sends the request ID' do
      message = described_class.new(request_id: 1234)

      expect(message.preprocess).to eq([98, 1234])
    end
  end

  describe IB::Messages::Outgoing::CancelHeadTimeStamp do
    it 'omits the zero version and sends the request ID' do
      message = described_class.new(id: 1234)

      expect(message.preprocess).to eq([90, 1234])
    end
  end

  describe IB::Messages::Outgoing::CancelHistogramData do
    it 'omits the zero version and sends the request ID' do
      message = described_class.new(id: 1234)

      expect(message.preprocess).to eq([89, 1234])
    end
  end
end
