require_relative 'spec_helper'

RSpec.describe IB::Messages::Outgoing::RequestMarketData do
  let(:contract) { stock }
  let(:message) do
    described_class.new(
      id: 3884,
      contract: contract,
      snapshot: true,
      regulatory_snapshot: false,
      tick_list: [100, 101]
    )
  end

  it 'exposes its message metadata and encoded input' do
    expect(message.message_type).to eq(:RequestMarketData)
    expect(message.message_id).to eq(1)
    expect(described_class.version).to eq(11)
    expect(message.data).to include(contract: contract, id: 3884, snapshot: true)
    expect(message.to_human).to include('RequestMarketData')
  end

  it 'encodes the request ID, contract, legs, and market-data options' do
    expect(message.encode).to eq([
      [1, 11],
      [],
      [
        3884,
        contract.serialize_short,
        [],
        false,
        '100,101',
        true,
        false,
        ''
      ]
    ])
  end

  it 'flattens booleans and removes omitted fields for transport' do
    expect(message.preprocess).to eq([
      1, 11, 3884,
      '', 'MSFT', 'STK', '', '', '', 0.0, 'SMART', 'NASDAQ', 'USD', '', '',
      0, '100,101', 1, 0, ''
    ])
    expect(message.to_s).to eq(message.preprocess.join('-'))
  end

  it 'uses a ticker_id as the request ID and clears the original keys' do
    message = described_class.new(ticker_id: 42, contract: contract)

    expect(message.preprocess.first(4)).to eq([1, 11, 42, ''])
    expect(message.data[:id]).to be_nil
    expect(message.data[:ticker_id]).to be_nil
  end

  context 'with a combination contract' do
    let(:contract) { bag }

    it 'includes combo legs' do
      encoded_contract = contract.serialize_short
      legs = message.encode.dig(2, 2)

      expect(encoded_contract).to include('BAG')
      expect(legs).to eq([
        2,
        [
          [273567, 1, 'BUY', 'SMART'],
          [274165, 1, 'SELL', 'SMART']
        ]
      ])
    end
  end
end
