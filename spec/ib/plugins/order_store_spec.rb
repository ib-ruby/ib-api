require "main_helper"

describe 'IB::OrderStore' do
  before(:all) do
    establish_connection 'gateway'
    IB::Connection.current.activate_plugin :order_prototypes, :order_store
    IB::Connection.current.send :initialize_order_store!
  end

  after(:all) { close_connection }

  let(:contract) do
    IB::Stock.new symbol: 'GE', exchange: 'SMART', currency: 'USD'
  end

  let(:order) do
    IB::Limit.order size: 100, price: 15.50, contract: contract, account: ACCOUNT
  end

  let(:commission_report) do
    IB::Messages::Incoming::CommissionReport.new(
      exec_id: 'EXEC123',
      commission: 5.55,
      currency: 'USD'
    )
  end

  let(:commission_report_nil) do
    IB::Messages::Incoming::CommissionReport.new(
      exec_id: 'EXEC456',
      commission: nil,
      currency: 'USD'
    )
  end

  let(:temp_file) { "/tmp/#{ACCOUNT}.orders" }

  before do
    IB::OrderStore.base_dir = '/tmp'
    File.delete(temp_file) if File.exist?(temp_file)
  end

  after do
    File.delete(temp_file) if File.exist?(temp_file)
  end

  describe '.build_entry' do
    it 'produces a pipe-delimited string with all fields' do
      entry = IB::OrderStore.build_entry(order, commission_report)

      parts = entry.split(' | ').map(&:strip)
      expect(parts[0]).to eq('[]')  # local_id is nil (not assigned by TWS)
      expect(parts[1]).to eq(contract.con_id.to_s)
      expect(parts[2]).to include('GE')
      expect(parts[2]).to include('Stock')
      expect(parts[3]).to eq('manual')
      expect(parts[5]).to include('5.55')
      expect(parts[6]).to be_a(String)
    end

    it 'defaults strategy to "manual" when algo_strategy is blank' do
      entry = IB::OrderStore.build_entry(order, commission_report)
      parts = entry.split(' | ').map(&:strip)
      expect(parts[3]).to eq('manual')
    end
  end

  describe '.store' do
    it 'writes a header and entry for a new file' do
      IB::OrderStore.store(order, commission_report)

      expect(File.exist?(temp_file)).to be true
      lines = File.readlines(temp_file)
      expect(lines.first.strip).to start_with('# order_id | con_id | contract')
      expect(lines.size).to eq(2)
    end

    it 'appends entries to an existing file' do
      IB::OrderStore.store(order, commission_report)
      IB::OrderStore.store(order, commission_report)

      lines = File.readlines(temp_file)
      expect(lines.size).to eq(3)
      expect(lines.first).to start_with('# order_id | con_id | contract')
    end

    it 'uses base_dir for the file path' do
      IB::OrderStore.base_dir = '/tmp'
      IB::OrderStore.store(order, commission_report)

      expect(File.exist?(temp_file)).to be true
    end

    it 'skips storing when order is nil' do
      IB::OrderStore.store(nil, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when order has no contract' do
      order.contract = nil
      IB::OrderStore.store(order, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when order has no account' do
      order.account = nil
      IB::OrderStore.store(order, commission_report)
      expect(File.exist?(temp_file)).to be false
    end

    it 'skips storing when commission report has no commission' do
      IB::OrderStore.store(order, commission_report_nil)
      expect(File.exist?(temp_file)).to be false
    end
  end
end
