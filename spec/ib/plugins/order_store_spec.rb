require "main_helper"
require_relative '../../../plugins/ib/order-store'

describe IB::OrderStore do
  before(:all) do
    establish_connection 'gateway'
    IB::Connection.current.activate_plugin :order_store
  end

  after(:all) { close_connection }

  let(:contract) do
    IB::Stock.new symbol: 'GE', exchange: 'SMART', currency: 'USD'
  end

  let(:order) do
    IB::Order.new(
      local_id: 42,
      perm_id: 10001,
      side: :buy,
      total_quantity: 100,
      order_type: :limit,
      limit_price: 15.50,
      tif: :day,
      account: ACCOUNT,
      algo_strategy: 'Vwap'
    )
    order.contract = contract
    order
  end

  let(:commission_report) do
    IB::Messages::Incoming::CommissionReport.new(
      exec_id: 'EXEC123',
      commission: 5.55,
      currency: 'USD'
    )
  end

  let(:temp_file) { '/tmp/test_orders_12345.orders' }

  before do
    described_class.base_dir = '/tmp'
    File.delete(temp_file) if File.exist?(temp_file)
  end

  after do
    File.delete(temp_file) if File.exist?(temp_file)
  end

  describe '.build_entry' do
    it 'produces a pipe-delimited string with all fields' do
      entry = described_class.build_entry(order, commission_report)

      parts = entry.split(' \\| ').map(&:strip)
      expect(parts[0]).to eq('[42]')
      expect(parts[1]).to eq(contract.con_id.to_s)
      expect(parts[2]).to include('GE')
      expect(parts[2]).to include('STK')
      expect(parts[3]).to eq('Vwap')
      expect(parts[4]).to include('LMT')
      expect(parts[4]).to include('BUY')
      expect(parts[4]).to include('100')
      expect(parts[5]).to include('5.55')
      expect(parts[6]).to be_a(String)
    end

    it 'defaults strategy to "manual" when algo_strategy is blank' do
      order.algo_strategy = ''
      entry = described_class.build_entry(order, commission_report)
      parts = entry.split(' \\| ').map(&:strip)
      expect(parts[3]).to eq('manual')
    end
  end

  describe '.store' do
    it 'writes a header and entry for a new file' do
      described_class.store(order, commission_report)

      expect(File.exist?(temp_file)).to be true
      lines = File.readlines(temp_file)
      expect(lines.first.strip).to start_with('# order_id | con_id | contract')
      expect(lines.size).to eq(2)
      expect(lines[1].split(' \\| ').map(&:strip)[0]).to eq('[42]')
    end

    it 'appends entries to an existing file' do
      described_class.store(order, commission_report)
      described_class.store(order, commission_report)

      lines = File.readlines(temp_file)
      expect(lines.size).to eq(3)
      expect(lines.first).to start_with('# order_id | con_id | contract')
    end

    it 'uses base_dir for the file path' do
      described_class.base_dir = '/tmp'
      described_class.store(order, commission_report)

      expect(File.exist?(temp_file)).to be true
    end

    it 'skips storing when order is nil' do
      described_class.store(nil, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when order has no contract' do
      order.contract = nil
      described_class.store(order, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when order has no account' do
      order.account = nil
      described_class.store(order, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when commission report has no commission' do
      commission_report.commission = nil
      described_class.store(order, commission_report)
      expect(File.exist?(temp_file)).to be false
    end
  end
end

describe IB::OrderStorePlugin do
  before(:all) do
    establish_connection 'gateway'
    IB::Connection.current.activate_plugin :order_store
  end

  after(:all) do
    clean_connection
  end

  it 'adds initialize_order_store! to Connection' do
    expect(IB::Connection.current).to respond_to(:initialize_order_store!)
  end
end
