# Deliberately offline: no spec_helper / establish_connection, the plugin is
# activated on a dummy connection and its only input are account values
require "ib-api"

IB::Connection.new( host: 'localhost:1' ).activate_plugin 'currency-close'

describe "IB::CurrencyClose" do
  AccountValue = Struct.new(:key, :value, :currency)

  def the_account *values
    the_account = IB::Account.new( account: 'U7274612' )
    the_account.define_singleton_method(:account_data_scan) do |pattern, currency=nil|
      values.find_all { |x| x.key.match(pattern) && (currency.nil? || x.currency == currency.upcase) }
    end
    the_account
  end

  let(:values) do
    [ AccountValue.new(:NetLiquidation,       "1850000.0", "EUR"),
      AccountValue.new(:TotalCashBalance,     "23915.0",   "USD"),
      AccountValue.new(:TotalCashBalance,     "11690.80",  "AUD"),
      AccountValue.new(:TotalCashBalance,     "7000.0",    "SGD"),
      AccountValue.new(:TotalCashBalance,     "1200.0",    "EUR") ]
  end

  let(:account) { the_account *values }

  describe "account data" do
    it("reads the base currency") { expect( account.base_currency ).to eq "EUR" }
    it("reads a balance")         { expect( account.currency_balance("usd") ).to eq 23915.0 }
    it("reads a missing balance as zero") { expect( account.currency_balance("CHF") ).to eq 0.0 }
  end

  describe "the quoted pair" do
    it "quotes the strong currency first" do
      order, contract = account.currency_close_order("AUD")
      expect( [contract.symbol, contract.currency] ).to eq %w[ EUR AUD ]
      expect( contract.description ).to eq "EURAUD"
      expect( contract.exchange ).to eq "IDEALPRO"
    end

    it "knows the minor currencies as well" do
      _, contract = account.currency_close_order("SGD")
      expect( contract.description ).to eq "EURSGD"
    end

    it("carries no local_symbol") { expect( account.currency_close_order("AUD").last.local_symbol.to_s ).to be_empty }
  end

  describe "the quantity" do
    it "puts a second leg balance into cash_qty" do
      order, _ = account.currency_close_order("USD")
      expect( order.action ).to eq :buy
      expect( order.cash_qty ).to eq 23915
      expect( order.total_quantity ).to eq 0
    end

    it "puts a first leg balance into total_quantity" do
      account = the_account AccountValue.new(:NetLiquidation, "1850000.0", "USD"),
                            AccountValue.new(:TotalCashBalance, "10000.0", "EUR")
      order, contract = account.currency_close_order("EUR")
      expect( [contract.symbol, contract.currency] ).to eq %w[ EUR USD ]
      expect( order.action ).to eq :sell
      expect( order.total_quantity ).to eq 10000
      expect( order.cash_qty.to_i ).to eq 0
    end

    it "buys back what is owed" do
      account = the_account AccountValue.new(:NetLiquidation, "1850000.0", "EUR"),
                            AccountValue.new(:TotalCashBalance, "-11690.80", "AUD")
      order, _ = account.currency_close_order("AUD")
      expect( order.action ).to eq :sell
      expect( order.cash_qty ).to eq 11690.8
    end

    it("is a market order for today") do
      order, _ = account.currency_close_order("USD")
      expect( order.order_type ).to eq :market
      expect( order.tif ).to eq :day
    end
  end

  describe "refusals" do
    it("the base currency") do
      expect{ account.currency_close_order("EUR") }.to raise_error(IB::Error, /EUR is the base currency/)
    end

    it("a currency without balance") do
      expect{ account.currency_close_order("CHF") }.to raise_error(IB::Error, /No CHF balance to close/)
    end

    it("a currency which is not quoted") do
      expect{ account.currency_close_order("TRY") }.to raise_error(IB::Error, %r{No currency pair known for TRY/EUR})
    end

    it("an unquoted currency with a balance, quoting comes first") do
      account = the_account AccountValue.new(:NetLiquidation, "1850000.0", "EUR"),
                            AccountValue.new(:TotalCashBalance, "5000.0", "MXN")
      expect{ account.currency_close_order("MXN") }.to raise_error(IB::Error, %r{No currency pair known for MXN/EUR})
    end
  end

  describe "close_currency" do
    it "places what currency_close_order builds" do
      placed = []
      allow(account).to receive(:place_order) do |order:, contract:, auto_adjust:|
        placed << [order, contract, auto_adjust]
      end

      account.close_currency("USD")

      expect( placed.size ).to eq 1
      expect( placed.first.first.cash_qty ).to eq 23915
      expect( placed.first[1].description ).to eq "EURUSD"
      expect( placed.first[2] ).to eq false
    end
  end
end
