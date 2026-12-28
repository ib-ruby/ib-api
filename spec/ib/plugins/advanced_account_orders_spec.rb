require 'main_helper'
require 'order_helper'

=begin
Integration test of the transmitting methods of the advanced-account plugin.

Needs a connection to a paper-trading account. Everything is done with the
SAMPLE contract of spec.yml:

  preview           -- transmits a what-if order, which is never executed
  place_order/place -- transmits one limit order far below the market price.
                       It is cancelled by the #cancel examples and by after(:all)
  modify_order      -- modifies that order
  cancel            -- cancels it
  close             -- only the branch which detects no position is exercised.
                       Closing a real position is not tested on purpose.

The orders which are already present when the connection is established are
never touched. Every order which is transmitted here carries tif: :day, so that
a run which is killed midway cannot leave a persistent order behind.

Like every spec which calls establish_connection, this file has to be run in a
process of its own.
=end

describe 'Advanced-Account plugin: transmitting orders' do

  before(:all) do
    establish_connection 'managed-accounts'
    @ib = IB::Connection.current
    @ib.activate_plugin 'advanced-account', 'order-prototypes'
    @account = @ib.clients.detect{|a| a.account == ACCOUNT }
    @foreign_orders =  @account.orders.map(&:local_id)
    @placed = []
    @order_ref = "ib-api-integration-#{SecureRandom.hex(8)}"
    @contract =  IB::Stock.new( symbol: SAMPLE.symbol, currency: 'USD', exchange: 'SMART' ).verify.first
    puts "Contract: #{@contract.to_human}   Orders before: #{@foreign_orders}"
  end

  after(:all) do
    if @ib.connected?
      @ib.clear_received :OpenOrder, :OpenOrderEnd
      @ib.send_message :RequestAllOpenOrders
      @ib.wait_for :OpenOrderEnd, 5
      local_ids = @ib.received[:OpenOrder].select do |message|
        message.order.order_ref == @order_ref
      end.map(&:local_id)
      @placed.compact.each { |local_id| local_ids << local_id }
      @ib.cancel_order(*local_ids.uniq) unless local_ids.empty?
    end
    close_connection
  end

  let( :account ) { @account }

  # The market data entitlements of a paper account are not guaranteed
  def reference_price
    return @reference_price if defined? @reference_price
    @reference_price =  begin
                          get_contract_price( contract: @contract )
                        rescue StandardError => e
                          puts "No market data received: #{e.class} #{e.message}"
                          nil
                        end
  end

  # place_order does not unsubscribe its Alert- and OpenOrder-handlers when it
  # exits through an exception. A handler which is left over then crashes the
  # reader thread as soon as the next message arrives, and Thread#join reports
  # that crash to whichever thread disconnects. The dead reader is therefore
  # discarded first; reconnecting clears all subscribers.
  def reconnect
    @ib.instance_variable_set(:@reader_thread, nil) unless @ib.send(:reader_running?)
    @ib.reconnect
  end

  # The order-record as TWS currently stores it. Comparing the price against
  # this avoids trusting the first OpenOrder-echo: while an order is parked
  # outside of market hours TWS re-states it, and one of those re-states may
  # still carry the state before the modification.
  def tws_order( perm_id )
    @ib.clear_received :OpenOrder, :OpenOrderEnd
    @ib.send_message :RequestAllOpenOrders
    @ib.wait_for :OpenOrderEnd, 5
    @ib.received[:OpenOrder].detect{|m| m.order.perm_id.to_i == perm_id.to_i } &.order
  end

  describe '#preview' do
    before(:all) do
      @order = IB::Limit.order(action: :buy, size: 100, tif: :day,
                               price: 0.01, order_ref: @order_ref)
      @preview =  @account.preview( order: @order, contract: @contract )
    end

    it 'returns the order which TWS has presubmitted' do
      expect( @preview ).to be_a IB::Order
      expect( @preview.status ).to match /PreSubmitted/
    end

    it 'erases the local_id and the what_if-flag of the result' do
      expect( @preview.local_id ).to be_nil
      expect( @preview.what_if ).to be_falsey
    end

    it 'assigns the contract to the result' do
      expect( @preview.contract.con_id ).to eq @contract.con_id
    end

    it 'delivers the margin forecast' do
      forecast =  @preview.order_state.forecast
      expect( forecast.keys ).to include( :init_margin, :maint_margin, :equity_with_loan )
    end

    it 'does not place an order' do
      @ib.clear_received :OpenOrder, :OpenOrderEnd
      @ib.send_message :RequestOpenOrders
      @ib.wait_for :OpenOrderEnd, 5
      expect( @ib.received[:OpenOrder].map{|m| m.order.local_id } & @placed ).to be_empty
    end

    it 'does not modify the order-record which is kept in the account' do
      pending 'preview erases the local_id of the order-record which process-orders has filed in account.orders'
      expect( account.orders.map(&:local_id) ).not_to include nil
    end
  end

  describe '#place_order' do
    before(:all) do
      skip 'no market data for the sample contract' unless reference_price
      @order = IB::Limit.order(action: :buy, size: 100, tif: :day,
                               price: (reference_price * 0.9).round(2),
                               order_ref: @order_ref)
      @placed_order =  @account.place_order( order: @order, contract: @contract )
      @placed << @placed_order.local_id
    end

    after(:all) { @account.cancel( order: @placed_order ) if @placed_order }

    subject { @placed_order }

    it { is_expected.to be_a IB::Order }

    it 'is registered as a live order' do
      expect( subject.local_id ).to be_an Integer
      expect( subject.perm_id ).to be_an Integer
      expect( subject.status ).to match /Submit/
    end

    it 'is transmitted for the active account' do
      expect( subject.account ).to eq ACCOUNT
    end

    it 'converts the size to a positive quantity' do
      expect( subject.total_quantity.to_d ).to be > 0
      expect( [:buy, :sell] ).to include subject.action
    end

    it 'provides the contract' do
      expect( subject.contract.con_id ).to eq @contract.con_id
    end

    it 'keeps an alias for the placement' do
      expect( account.method(:place) ).to eq account.method(:add)
      expect( account.method(:place_order) ).to eq account.method(:add)
    end

    it 'registers the order in the account' do
      expect( account.orders.map(&:local_id) ).to include subject.local_id
    end

    it 'does not erase the orders which were already present' do
      expect( account.orders.map(&:local_id) ).to include(*@foreign_orders)
    end

    it 'is found by locate_order' do
      expect( account.locate_order( local_id: subject.local_id ).perm_id ).to eq subject.perm_id
      expect( account.locate_order( perm_id: subject.perm_id ).local_id ).to eq subject.local_id
      expect( account.locate_order( order_ref: @order_ref ).local_id ).to eq subject.local_id
      expect( account.locate_order( con_id: @contract.con_id, status: /Submitted/ ).local_id ).to eq subject.local_id
    end

    it 'is visible as an open order of TWS' do
      @ib.clear_received :OpenOrder, :OpenOrderEnd
      @ib.send_message :RequestOpenOrders
      @ib.wait_for :OpenOrderEnd, 5
      expect( @ib.received[:OpenOrder].map{|m| m.order.local_id } ).to include subject.local_id
    end

    describe '#modify_order' do
      before(:all) do
        @alerts = []
        @alert_subscription =  @ib.subscribe( :Alert ) do |msg|
          @alerts << msg if msg.error_id.to_i == @placed_order.local_id.to_i
        end
      end

      after(:all){ @ib.unsubscribe @alert_subscription }

      def alerts
        @alerts.map(&:to_human)
      end

      it 'transmits a modified price' do
        skip 'no market data for the sample contract' unless reference_price
        @placed_order.limit_price = (reference_price * 0.85).round(2)
        result =  account.modify_order( order: @placed_order )
        expect( result ).to be_a IB::Order
        expect( result.local_id ).to eq @placed_order.local_id
        expect( tws_order( @placed_order.perm_id ) &.limit_price &.to_d )
          .to eq( @placed_order.limit_price.to_d ), alerts.join("\n")
      end

      it 'modifies the order which is detected by its local_id' do
        skip 'no market data for the sample contract' unless reference_price
        #  locate_order inspects the status, so the order has to be refreshed
        #  from TWS before it can be detected
        @ib.clear_received :OpenOrder, :OpenOrderEnd
        @ib.send_message :RequestAllOpenOrders
        @ib.wait_for :OpenOrderEnd, 5
        stored =  account.orders.detect{|o| o.local_id.to_i == @placed_order.local_id.to_i }
        skip 'the order is not present in the account' unless stored
        stored.limit_price = (reference_price * 0.8 ).round(2)
        result =  account.modify_order( local_id: @placed_order.local_id )
        expect( result ).to be_a( IB::Order ), alerts.join("\n")
        expect( tws_order( @placed_order.perm_id ) &.limit_price &.to_d )
          .to eq stored.limit_price.to_d
      end

      it 'complains if no order is detectable' do
        expect{ account.modify_order( local_id: 99_999_999 ) }
          .to raise_error IB::Error, /No suitable IB::Order/
      end
    end

    describe '#cancel' do
      before(:all) do
        @statuses = []
        @subscription =  @ib.subscribe( :OrderStatus ) do |msg|
          @statuses << msg if msg.local_id.to_i == @placed_order.local_id.to_i
        end
        @account.cancel( order: @placed_order )
      end

      after(:all){ @ib.unsubscribe @subscription }

      it 'is announced as cancelled' do
        received =  @ib.wait_for( 5 ){ @statuses.any?{|m| m.status =~ /Cancel/ } }
        expect( received ).to be_truthy
      end

      it 'disappears from the open orders' do
        @ib.wait_for( 5 ){ @statuses.any?{|m| m.status =~ /^Cancel/ } }
        removed = @ib.wait_for( 10 ) do
          @ib.clear_received :OpenOrder, :OpenOrderEnd
          @ib.send_message :RequestAllOpenOrders
          @ib.wait_for :OpenOrderEnd, 5
          !@ib.received[:OpenOrder].map { |message| message.order.local_id }.include?(@placed_order.local_id)
        end
        expect( removed ).to be_truthy
      end

      it 'does not touch the orders of other sessions' do
        @ib.clear_received :OpenOrder, :OpenOrderEnd
        @ib.send_message :RequestAllOpenOrders
        @ib.wait_for :OpenOrderEnd, 5
        expect( @ib.received[:OpenOrder].map{|m| m.order.local_id } ).to include(*@foreign_orders)
      end
    end
  end

  describe '#close' do
    it 'refers to the portfolio_values' do
      empty_account =  IB::Account.new( account: ACCOUNT )
      expect{ empty_account.close( order: nil ) }
        .to raise_error IB::Error, /must only be called after initializing portfolio_values/
    end

    it 'does not transmit anything if the contract is not present in the portfolio' do
      contract =  @contract
      skip "the sample contract is present in the portfolio" if
        @account.portfolio_values.any?{|p| p.contract.con_id == contract.con_id }
      order =  IB::Limit.order( action: :buy, size: 100, price: 1 )
      account.close( order: order, contract: contract )
      should_log /no position detected/
      @ib.clear_received :OpenOrder, :OpenOrderEnd
      @ib.send_message :RequestOpenOrders
      @ib.wait_for :OpenOrderEnd, 5
      expect( @ib.received[:OpenOrder].map{|m| m.order.local_id } & @placed ).to be_empty
    end
  end

  describe 'the margin gate' do
    #  TWS answers a what-if order on a paper account with zeroes, so the
    #  forecast is delivered here. Neither of these examples transmits anything
    def margin_forecast( init_margin, equity )
      state =  double( forecast: { init_margin: init_margin, equity_with_loan: equity } )
      allow( account ).to receive(:preview).and_return( double(order_state: state) )
    end

    it 'refuses the transmission if the forecast leaves less buffer than requested' do
      margin_forecast 900, 1000
      order =  IB::Limit.order( action: :buy, size: 100, price: 100 )
      expect{ account.add( order: order, contract: @contract, margin: 0.2 ) }
        .to raise_error IB::SymbolError, /Margin requirements not met/
      expect( account ).to have_received :preview
      expect( order.local_id ).to be_nil
    end

    it 'transmits if the forecast provides the requested buffer' do
      margin_forecast 100, 1000
      order =  IB::Limit.order( action: :buy, size: 100, price: 100 )
      allow( @ib ).to receive(:place_order).and_return 1234
      account.add( order: order, contract: @contract, margin: 0.1 )
      expect( account ).to have_received(:preview).ordered
      expect( @ib ).to have_received :place_order
    end

    it 'transmits if TWS sends no forecast, as it does on a paper account' do
      margin_forecast 0, 0
      order =  IB::Limit.order( action: :buy, size: 100, price: 100 )
      allow( @ib ).to receive(:place_order).and_return 1234
      account.add( order: order, contract: @contract, margin: 0.1 )
      should_log /Cannot check the margin requirements/
      expect( @ib ).to have_received :place_order
    end

    it 'keeps a what-if order a what-if order' do
      margin_forecast 100, 1000
      order =  IB::Limit.order( action: :buy, size: 100, price: 100, what_if: true )
      allow( @ib ).to receive(:place_order).and_return 1234
      account.add( order: order, contract: @contract, margin: 0.1 )
      expect( order.what_if ).to be_truthy
    end

    it 'leaves the order-object fit for transmission' do
      margin_forecast 100, 1000
      order =  IB::Limit.order( action: :buy, size: 100, price: 100 )
      allow( @ib ).to receive(:place_order).and_return 1234
      account.add( order: order, contract: @contract, margin: 0.1 )
      expect( order.what_if ).to be_falsey
      expect( order.transmit ).to be_truthy
      expect( order.contract.con_id ).to eq @contract.con_id
    end
  end

  describe 'refused orders' do

    it 'raises if a contract cannot be qualified' do
      pending 'the `No valid contract given` guard is unreachable, order.contract.contract_detail is dereferenced before it'
      order =  IB::Limit.order( action: :buy, size: 100, price: 100 )
      expect{ account.place_order( order: order,
               contract: IB::Stock.new( symbol: 'N0SuchSymBoL' ) ) }
        .to raise_error IB::Error, /No valid contract given/
    end

    it 'raises if TWS refuses a price which does not fit the min_tick' do
      skip 'no market data for the sample contract' unless reference_price
      order = IB::Limit.order(action: :buy, size: 100, tif: :day,
                              price: (reference_price * 0.9).round(3),
                              order_ref: @order_ref)
      rejected = nil
      transmitted = nil
      begin
        transmitted =  account.place_order( order: order, contract: @contract,
                                            auto_adjust: false )
      rescue IB::SymbolError => e
        rejected =  e.message
      end
      # if TWS accepts the order, it has to be cleaned up as well
      @placed << transmitted.local_id if transmitted
      expect( rejected ).to match /price/i
    ensure
      reconnect
    end
  end
end
