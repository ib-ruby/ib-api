require_relative 'spec_helper'

RSpec.describe IB::Messages::Outgoing::PlaceOrder do
  stub_server_version(165)

  let(:contract) { stock(symbol: 'F', primary_exchange: '') }
  let(:order) do
    IB::Order.new(
      total_quantity: 100,
      limit_price: 25,
      tif: :day,
      action: :buy
    )
  end
  let(:message) do
    described_class.new(local_id: 123, contract: contract, order: order)
  end

  it 'exposes its message metadata' do
    expect(message.message_type).to eq(:PlaceOrder)
    expect(message.message_id).to eq(3)
    expect(described_class.version).to eq(0)
    expect(message.to_human).to include('PlaceOrder')
  end

  it 'encodes the message ID, local order ID, and contract' do
    fields = message.encode

    expect(fields[0]).to eq([3, 123, []])
    expect(fields[1]).to eq(contract.serialize_short(:primary_exchange, :sec_id_type))
    expect(fields[2]).to eq(['BUY', 100, 'LMT', 25, ''])
    expect(fields[3]).to eq([
      'DAY', nil, nil, 'O', 0, nil, true, 0, false, false, nil, 0, false, false
    ])
    expect(fields[4]).to eq([])
    expect(fields[5]).to eq(['', 0, nil, nil, [nil, nil, nil, nil]])
    expect(fields[6]).to eq('')
    expect(fields[7..]).to include(0, -1)
  end

  it 'flattens nested fields and converts booleans for transport' do
    fields = message.preprocess

    expect(fields.first(2 + contract.serialize_short(:primary_exchange, :sec_id_type).length)).to eq(
      [3, 123] + contract.serialize_short(:primary_exchange, :sec_id_type)
    )
    expect(fields).to include(1, 0)
    expect(fields).not_to include('do not include')
    expect(message.to_s).to eq(fields.join('-'))
  end

  it 'uses the order contract when no explicit contract is supplied' do
    order.contract = contract
    message = described_class.new(local_id: 124, order: order)

    expect(message.encode[1]).to eq(contract.serialize_short(:primary_exchange, :sec_id_type))
  end

  it 'rejects a missing contract' do
    message = described_class.new(local_id: 125, order: IB::Order.new(total_quantity: 1))

    expect { message.encode }.to raise_error(IB::Error, /contract has to be specified/)
  end

  context 'with a combination contract' do
    let(:contract) { bag }

    it 'serializes combo legs and routing parameters' do
      fields = message.encode

      expect(fields[4]).to eq([
        [
          2,
          [
            [273567, 1, 'BUY', 'SMART', 0, 0, '', -1],
            [274165, 1, 'SELL', 'SMART', 0, 0, '', -1]
          ]
        ],
        0,
        0
      ])
    end
  end

  context 'with extended order fields' do
    let(:order) do
      IB::Order.new(
        total_quantity: 100,
        limit_price: 25,
        tif: :day,
        action: :buy,
        discretionary_up_to_limit_price: true,
        use_price_management_algo: true,
        duration: 5,
        post_to_ats: 1,
        auto_cancel_parent: true,
        advanced_order_reject: true,
        manual_order_time: '20260101 10:00:00',
        customer_account: 'CUSTOMER',
        professional_account: true
      )
    end

    it 'serializes fields supported by the paper-gateway server version' do
      fields = message.encode

      expect(fields.last(6)).to eq([true, true, 5, 1, true, []])
    end

    it 'adds fields introduced after the paper-gateway server version' do
      allow(IB::Connection).to receive(:current).and_return(double(server_version: 184))

      expect(message.encode.last(4)).to eq([
        '20260101 10:00:00', [], 'CUSTOMER', true
      ])
    end
  end
end
