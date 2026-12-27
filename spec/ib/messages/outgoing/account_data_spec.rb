require_relative 'spec_helper'

RSpec.describe 'account data requests' do
  describe IB::Messages::Outgoing::RequestAccountData do
    it 'exposes metadata, subscription, and account code' do
      message = described_class.new(subscribe: true, account_code: 'DU123')

      expect(message.message_type).to eq(:RequestAccountData)
      expect(message.message_id).to eq(6)
      expect(described_class.version).to eq(2)
      expect(message.subscribe).to be(true)
      expect(message.account_code).to eq('DU123')
      expect(message.to_human).to include('RequestAccountData')
    end

    it 'encodes and flattens the subscription fields' do
      message = described_class.new(subscribe: true, account_code: 'DU123')

      expect(message.encode).to eq([[6, 2], [], [true, 'DU123']])
      expect(message.preprocess).to eq([6, 2, 1, 'DU123'])
      expect(message.to_s).to eq('6-2-1-DU123')
    end

    it 'preserves a false subscription flag' do
      message = described_class.new(subscribe: false, account_code: 'DU123')

      expect(message.preprocess).to eq([6, 2, 0, 'DU123'])
    end
  end

  describe IB::Messages::Outgoing::RequestAccountSummary do
    it 'sends the request ID, group, and comma-separated tags' do
      message = described_class.new(
        request_id: 22,
        group: 'All',
        tags: 'NetLiquidation,TotalCashValue'
      )

      expect(message.preprocess).to eq([
        62, 1, 22, 'All', 'NetLiquidation,TotalCashValue'
      ])
    end

    it 'defaults the group to All' do
      message = described_class.new(request_id: 23, tags: 'SMA')

      expect(message.preprocess).to eq([62, 1, 23, 'All', 'SMA'])
    end
  end

  describe IB::Messages::Outgoing::RequestPositionsMulti do
    it 'sends the account and model code' do
      message = described_class.new(request_id: 24, account: 'DU123', model_code: 'Model1')

      expect(message.preprocess).to eq([74, 1, 24, 'DU123', 'Model1'])
    end

    it 'defaults to all accounts and preserves a nil model code' do
      message = described_class.new(request_id: 25)

      expect(message.preprocess).to eq([74, 1, 25, 'ALL', nil])
    end
  end

  describe IB::Messages::Outgoing::RequestAccountUpdatesMulti do
    it 'sends account, model, and ledger/NLV options' do
      message = described_class.new(
        request_id: 26,
        account: 'DU123',
        model_code: 'Model1',
        leger_and_nlv: true
      )

      expect(message.preprocess).to eq([76, 1, 26, 'DU123', 'Model1', 1])
    end

    it 'keeps an explicit false option instead of replacing it with a default' do
      message = described_class.new(
        request_id: 27,
        account: 'ALL',
        model_code: '',
        leger_and_nlv: false
      )

      expect(message.preprocess).to eq([76, 1, 27, 'ALL', '', 0])
    end
  end
end
