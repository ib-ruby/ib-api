# frozen_string_literal: true

require "main_helper"
require "stringio"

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
  end

  describe IB::Protobuf::Requests do
    it "omits an unspecified account-update model code" do
      request = described_class.build(:request_account_updates_multi, request_id: 42)

      expect(request.to_h).to eq(reqId: 42, account: "ALL", ledgerAndNLV: false)
    end

    it "preserves an explicit account-update model code" do
      request = described_class.build(:request_account_updates_multi, request_id: 42, model_code: "Core")

      expect(request.to_h).to include(modelCode: "Core")
    end
  end

  describe IB::Protobuf::Models do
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
