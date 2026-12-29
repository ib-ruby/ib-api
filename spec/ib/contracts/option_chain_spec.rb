require 'integration_helper'

RSpec.shared_examples 'option_chain' do

    it "values point to Options with different Expiries"   do
      subject.values.each do | v |
        expect( v ).to be_an Array
        v.each{| c | expect(c).to be_a IB::Option }
        expiries = v.map(&:last_trading_day)
        expect(expiries).not_to be_empty
        expect(expiries.each_cons(2).all? { |first, second| first < second }).to be(true)
      end  # values
    end # it
end
RSpec.shared_examples 'otm/itm_chain' do

    it "has numeric keys" do
    # size = count + atm-option
      expect( subject.keys.size ).to be_between(2, 5)
      subject.keys.each{ |y| expect(y).to be_a BigDecimal }
    end
 end

RSpec.describe 'IB::Contract.option_chain' , #:if => :us_trading_hours,
         :connected => true, :integration => true  do

  before(:all) do
    establish_contract_connection
      IB::Connection.current.activate_plugin 'symbols', 'option-chain'
  end

  after(:all) do
    close_connection
  end

  let( :wfc ){ IB::Symbols::Stocks.wfc }

  context "verify" do
    it "is verified" do
      w= wfc.verify.first
      expect(w.con_id).not_to be_zero
    end
  end
  context 'read complete Option chain' do

   subject do
     IB::Symbols::Stocks.wfc.option_chain(ref_price: 77.5) do |groups|
       [groups[-1].first(2), groups[0].last(2)].flatten
     end
   end

    it {is_expected.to be_a Hash }
    it "has numeric keys" do
      expect( subject.keys.size ).not_to be_zero
      subject.keys.each{ |y| expect(y).to be_a BigDecimal }
    end

    it_behaves_like 'option_chain'
  end   # context

  context  'itm put options'  do
   subject{ IB::Symbols::Stocks.wfc.itm_options( right: :put, ref_price: 75, count: 2) }
    it_behaves_like 'option_chain'
    it_behaves_like 'otm/itm_chain'
  end
  context  'otm put options'  do
   subject{ IB::Symbols::Stocks.wfc.otm_options( right: :put, ref_price: 75, count: 2) }
    it_behaves_like 'option_chain'
    it_behaves_like 'otm/itm_chain'
  end
  context  'itm call options'  do
   subject{ IB::Symbols::Stocks.wfc.itm_options( right: :call, ref_price: 75, count: 2) }
    it_behaves_like 'option_chain'
    it_behaves_like 'otm/itm_chain'
  end
  context  'otm call options'  do
   subject{ IB::Symbols::Stocks.wfc.otm_options( right: :call, ref_price: 75, count: 2) }
    it_behaves_like 'option_chain'
    it_behaves_like 'otm/itm_chain'
  end

  context  'itm put options sorted by expiry'  do
   subject{ IB::Symbols::Stocks.wfc.itm_options( right: :put, ref_price: 75, count: 2, sort: :expiry) }
    it "has numeric keys" do
      subject.keys.each{ |y| expect(y).to be_a Integer }
    end
    it "has appropiate strikes assigned to each expiry" do
      # Some strike/expiry pairs are not defined by TWS and are filtered out.
      expect(subject.values).not_to be_empty
      subject.values.each { |expiry| expect(expiry).to all(be_a(IB::Option)) }
    end
  end
end # Request Options Market Data
