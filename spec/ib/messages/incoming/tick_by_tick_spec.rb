# frozen_string_literal: true

require 'ib-api'

RSpec.describe IB::Messages::Incoming::TickByTick do
  def frame(*fields)
    body = fields.join("\0") + "\0"
    [body.bytesize].pack('N') + body
  end

  def trade(timestamp)
    frame(99, 7, 2, timestamp, '101.25', 3, 0, 'TEST', '')
  end

  let(:logger) { Logger.new(nil) }
  let(:connection) { IB::Connection.new(logger: logger) }
  let(:socket) { double('socket') }

  around do |example|
    previous_connection = IB::Connection.current
    previous_logger = IB::Connection.logger
    example.run
  ensure
    IB::Connection.current = previous_connection
    IB::Connection.logger = previous_logger
  end

  before do
    connection.instance_variable_set(:@parser, IB::RawMessageParser.new(socket))
    connection.received = true
  end

  it 'skips a zero timestamp and delivers the next tick in the same socket read' do
    ticks = []
    connection.subscribe(:TickByTick) { |tick| ticks << tick }
    batch = trade(1_700_000_000) + trade(0) + frame(99, 8, 3, 1_700_000_001, 101, '101.25', 4, 5, 0)
    allow(socket).to receive(:recvfrom).and_return([batch])

    connection.send(:process_message)

    expect(ticks.map(&:time)).to eq([Time.at(1_700_000_000), Time.at(1_700_000_001)])
    expect(ticks.first.data).to include(ticker_id: 7, tick_type: 2, price: 101.25, size: 3)
    expect(ticks.last.data).to include(ticker_id: 8, tick_type: 3, bid_price: 101, ask_price: 101.25)
    expect(connection.received[:TickByTick]).to eq(ticks)
  end

  it 'discards missing, malformed and unset times and continues on subsequent reads' do
    invalid = ['', ' ', '-1', 'invalid', '20261217', '2147483647', '1700000000ms', '1700000000000']
    batch = frame(99, 7, 1) + invalid.map { |value| trade(value) }.join
    allow(socket).to receive(:recvfrom).and_return([batch], [frame(99, 9, 4, 2_147_483_648, '101.5')])

    connection.send(:process_message)
    expect(connection.received[:TickByTick]).to be_empty
    connection.send(:process_message)
    expect(connection.received[:TickByTick].map(&:time)).to eq([Time.at(2_147_483_648)])
  end

  it 'keeps calendar dates on historical messages' do
    allow(socket).to receive(:recvfrom).and_return([trade('') + frame(88, 42, '20261217')])
    connection.send(:process_message)
    expect(connection.received[:HeadTimeStamp].first.date).to eq(Date.new(2026, 12, 17))
  end

  it 'limits timestamp warnings to one per connection per minute' do
    allow(socket).to receive(:recvfrom).and_return([trade('invalid')])
    allow(Process).to receive(:clock_gettime).and_call_original
    allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(10, 69, 70)
    expect(logger).to receive(:warn).with('Skipping TickByTick with invalid timestamp').twice

    3.times { connection.send(:process_message) }
  end

  it 'does not swallow date errors raised by subscribers' do
    allow(socket).to receive(:recvfrom).and_return([trade(1_700_000_000)])
    connection.subscribe(:TickByTick) { raise Date::Error, 'subscriber failure' }
    expect { connection.send(:process_message) }.to raise_error(Date::Error, 'subscriber failure')
  end
end
