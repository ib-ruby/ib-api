require 'combo_helper'

RSpec.describe "IB::Vertical" do
  before(:all) do
    establish_connection :gateway
    IB::Connection.current.activate_plugin 'spread-prototypes'
    IB::Connection.current.activate_plugin 'order-prototypes'
    IB::Connection.current.activate_plugin 'symbols'
#    IB::Connection.current.activate_plugin 'roll'
#    IB::Connection.current.activate_plugin 'market-price'
    IB::Connection.current.subscribe( :Alert ){|y|  puts y.to_human }
  end

  after(:all) do
    close_connection
  end


  context "fabricate with master-option" do
    subject { IB::Vertical.fabricate IB::Symbols::Options.stoxx.merge(strike: 5800) , sell: 6100}
    it{ is_expected.to be_a IB::Bag }
    it_behaves_like 'a valid Estx Combo'
    
      
  end

  context "build with underlying"  do
    subject{ IB::Vertical.build from: IB::Symbols::Index.stoxx, buy: 5800, sell: 7000, expiry: IB::Option.next_expiry  }

    it{ is_expected.to be_a IB::Spread }
    it_behaves_like 'a valid Estx Combo'
  end
  context "build with option" do 
    subject{ IB::Vertical.build from: IB::Symbols::Options.stoxx.merge( strike: 6100), buy: 5900 }

    it{ is_expected.to be_a IB::Spread }
    it_behaves_like 'a valid Estx Combo'
  end
end
