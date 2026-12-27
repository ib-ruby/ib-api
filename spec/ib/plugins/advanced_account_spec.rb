require 'main_helper'

=begin
Integration test of the advanced-account plugin.

Needs a connection to a (paper) TWS/Gateway account. It exercises the parts of
the plugin which do not transmit anything:

  account_data_scan, locate_order, locate_contract, complex_position,
  organize_portfolio_positions

Order transmission (preview, place_order, modify_order, cancel, close) is
covered by spec/ib/plugins/advanced_account_orders_spec.rb
=end

describe 'Advanced-Account plugin' do

  before(:all) do
    establish_connection 'managed-accounts'
    @ib = IB::Connection.current
    @ib.activate_plugin 'advanced-account'
    @account = @ib.clients.detect{|a| a.account == ACCOUNT }
    puts "Positions: #{@account.portfolio_values.size}   " \
         "Contracts: #{@account.contracts.size}   " \
         "AccountValues: #{@account.account_values.size}   " \
         "Orders: #{@account.orders.size}"
  end

  after(:all) { close_connection }

  subject( :account ) { @account }

  context 'Activation' do
    it 'extends IB::Account' do
      expect( IB::Account ).to include( IB::Advanced )
    end

    it 'provides the documented methods' do
      %w[ account_data_scan locate_order add place place_order modify_order modify
          preview close cancel organize_portfolio_positions
          locate_contract complex_position ].each do |method|
        expect( account ).to respond_to( method )
      end
    end

    it 'activates the plugins it depends upon' do
      expect( @ib.plugins ).to include( 'advanced-account', 'managed-accounts' )
    end

    it 'transmits without the order-flow plugin' do
      expect( @ib.plugins ).not_to include 'order-flow'
      expect( IB::Order.new ).not_to respond_to( :modify )
    end
  end

  context 'Account data' do
    subject( :values ) { account.account_values }

    it 'has downloaded the account_values' do
      expect( values ).to be_an Array
      expect( values.size ).to be > 10
      expect( values ).to all( be_a IB::AccountValue )
    end

    describe '#account_data_scan' do
      let( :currencies ) { values.map(&:currency).compact.reject{|c| c.blank? }.uniq }


      it 'finds items by a regexp key' do
        result =  account.account_data_scan( /NetLiq/ )
        expect( result ).to be_an Array
        expect( result ).not_to be_empty
        expect( result.all?{|x| x.key.to_s =~ /NetLiq/ } ).to be_truthy
      end

      it 'accepts a plain string as key' do
        key =  values.find{|x| x.currency.present? } &.key
        skip 'no currency carrying account_values received' unless key
        result =  account.account_data_scan( key.to_s )
        expect( result ).not_to be_empty
        expect( result.map(&:key) ).to include( key )
      end

      it 'ignores the case of the currency filter' do
        currency =  currencies.first
        skip 'no currencies received' unless currency
        result =  account.account_data_scan( //, currency.downcase )
        expect( result ).not_to be_empty
        expect( result.map(&:currency).uniq ).to eq [currency]
      end

      it 'combines key and currency filter' do
        item =  values.detect{|x| x.currency.present? }
        skip 'no currency carrying account_values received' unless item
        result =  account.account_data_scan( /^#{item.key}$/, item.currency.downcase )
        expect( result ).not_to be_empty
        expect( result ).to include( item )
        expect( result.map(&:currency).uniq ).to eq [item.currency]
      end

      it 'is the currency filter an empty string, it is ignored' do
        expect( account.account_data_scan( //, '' ).size ).to eq values.size
      end

      it 'returns an empty array if nothing matches' do
        expect( account.account_data_scan( /NoSuchKey/ ) ).to eq []
        expect( account.account_data_scan( /NetLiq/, 'XXX' ) ).to eq []
      end

      it 'the value-fields are strings to be converted by the user' do
        item =  account.account_data_scan( /NetLiq/ ).first
        expect( item.value ).to be_a String
        expect( Float(item.value) ).to be_a Float
      rescue ArgumentError
        fail "#{item.to_human} is not a numeric string"
      end
    end
  end

  context 'Contracts of the account' do
    describe '#locate_contract' do
      it 'finds the contract belonging to a con_id' do
        contract =  account.contracts.detect{|c| c.con_id.to_i > 0 }
        skip 'no contract with a con_id loaded' unless contract
        expect( account.locate_contract( contract.con_id ) ).to eq contract
      end

      it 'accepts the con_id as string' do
        contract =  account.contracts.detect{|c| c.con_id.to_i > 0 }
        skip 'no contract with a con_id loaded' unless contract
        expect( account.locate_contract( contract.con_id.to_s ).con_id ).to eq contract.con_id
      end

      it 'returns nil for an unknown con_id' do
        expect( account.locate_contract( 123456789 ) ).to be_nil
      end
    end
  end

  context 'Open orders' do
    describe '#locate_order' do
      it 'collects the open orders in the account' do
        expect( account.orders ).to be_an Array
        expect( account.orders ).to all( be_a IB::Order )
      end

      it 'finds an order by its local_id' do
        order =  account.orders.first
        skip 'no open orders present' unless order
        expect( account.locate_order( local_id: order.local_id ) ).to eq order
      end

      it 'finds an order by its perm_id' do
        order =  account.orders.detect{|o| o.perm_id.to_i > 0 }
        skip 'no order with a perm_id present' unless order
        expect( account.locate_order( perm_id: order.perm_id ).local_id ).to eq order.local_id
      end

      it 'returns nil if the id is not present' do
        expect( account.locate_order( local_id: 99_999_999 ) ).to be_nil
      end

      it 'filters by status' do
        order =  account.orders.detect{|o| o.order_state.status.present? }
        skip 'no open orders present' unless order
        status =  order.order_state.status
        expect( account.locate_order( local_id: order.local_id, status: status ) )
          .to eq order
        expect( account.locate_order( local_id: order.local_id, status: /NoSuchStatus/ ) )
          .to be_nil
      end

      it 'filters by con_id' do
        order =  account.orders.detect{|o| o.contract &.con_id.to_i.to_s =~ /^\d+$/ && o.contract.con_id.to_i > 0 }
        skip 'no order with a simple contract present' unless order
        expect( account.locate_order( con_id: order.contract.con_id ).local_id ).to eq order.local_id
      end

      it 'locates the submitted order without any parameter' do
        result =  account.locate_order
        expect( result ).to be_an( IB::Order ).or be_nil
      end
    end
  end

  describe '#organize_portfolio_positions' do
    # positions which are not covered by any watchlist are collected under
    # IB::Symbols::Unspecified, which is delivered by the symbols plugin
    before(:all){ @ib.activate_plugin 'symbols' }

    it 'collects the positions which are not member of a watchlist' do
      result =  account.organize_portfolio_positions( [] )
      if account.portfolio_values.empty?
        expect( result ).to eq({})
      else
        expect( result.keys ).to eq [ IB::Symbols::Unspecified ]
        #   { watchlist => [ [contract, [portfolio_values] ], ... ] }
        expect( result.values.first ).to all( be_a Array )
        contract, positions =  result.values.first.first
        expect( contract ).to be_a IB::Contract
        expect( positions ).to all( be_a IB::PortfolioValue )
        expect( account.focuses ).to eq result
      end
    end

    it 'groups the positions of a watchlist' do
      pending 'organize_portfolio_positions raises a TypeError: `z.first + pw` does not concatenate a PortfolioValue'
      watchlist =  account.portfolio_values.map(&:contract)
      result =  account.organize_portfolio_positions( [ watchlist ] )
      expect( result ).to be_a Hash
      contracts =  result.values.map{|watchlist| watchlist.map(&:first) }.flatten
      expect( contracts ).to match_array( watchlist.uniq(&:con_id) )
    end
  end

  describe '#complex_position' do
    before(:all){ @ib.activate_plugin 'symbols' }
    before(:each){ account.organize_portfolio_positions( [] ) }

    it 'returns the contract of a simple position' do
      position =  account.portfolio_values.detect{|p| p.contract.con_id.to_i > 0 }
      skip 'no position present' unless position
      expect( account.complex_position( position.contract ) ).to eq position.contract
    end

    it 'accepts a con_id as well' do
      position =  account.portfolio_values.detect{|p| p.contract.con_id.to_i > 0 }
      skip 'no position present' unless position
      expect( account.complex_position( position.contract.con_id ) ).to eq position.contract
    end

    it 'returns nil for a contract which is not present in the account' do
      expect( account.complex_position( 123456789 ) ).to be_nil
    end
  end
end
