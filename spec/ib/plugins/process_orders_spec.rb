require 'main_helper'

=begin
Integration test of the process-orders plugin.

Needs a connection to a (paper) TWS/Gateway account. Nothing is transmitted:

  OpenOrder / OrderStatus   -- are exercised with the messages which TWS sends
                               on RequestAllOpenOrders (also the orders of the
                               other client sessions of this login)
  ExecutionData             -- requires a fill. With a closed exchange there is
                               none, so the messages are provided as the plugin
                               would receive them
  CommissionReport          -- ditto
=end

describe 'Process-Orders plugin' do

  before(:all) do
    establish_connection 'process-orders'
    @ib = IB::Connection.current
    @account = @ib.clients.detect{|a| a.account == ACCOUNT }
  end

  after(:all){ close_connection }

  let( :account ) { @account }

  let( :synthetic_contract ) do
    IB::Stock.new( symbol: 'TEST', sec_type: :stock, currency: 'USD',
                   exchange: 'SMART', con_id: 471_100_001 )
  end

  # An order-record as the plugin keeps it in Account#orders
  def filed_order( local_id: 990_001, perm_id: local_id * 3, status: 'Submitted',
                   contract: synthetic_contract, account: ACCOUNT )
    IB::Order.new( local_id: local_id, perm_id: perm_id, account: account,
                   action: :buy, order_type: :limit, limit_price: 1,
                   total_quantity: 100 ).tap do |o|
      o.contract = contract
      o.order_states << IB::OrderState.new( local_id: local_id, perm_id: perm_id,
                                            status: status )
    end
  end

  # Connection#deliver is protected; it is the way a message reaches the
  # subscribers, and the only way to test the branches which need a fill
  def deliver_message( message )
    @ib.send(:deliver, message)
    message
  end

  def status_message( local_id: nil, perm_id: nil, status: )
    IB::Messages::Incoming::OrderStatus.new(
      order_state: { local_id: local_id, perm_id: perm_id, status: status } )
  end

  def execution_message( order, cumulative_quantity: )
    IB::Messages::Incoming::ExecutionData.new(
      request_id: 0,
      execution: { local_id: order.local_id, exec_id: 'test-execution',
                   account_name: order.account, side: 'BOT', quantity: 100,
                   price: 1, perm_id: order.perm_id,
                   cumulative_quantity: cumulative_quantity },
      contract: { con_id: order.contract.con_id, symbol: 'TEST' } )
  end

  context 'Activation' do
    it 'is loaded together with managed-accounts' do
      expect( @ib.plugins ).to include( 'process-orders', 'managed-accounts' )
    end

    it 'switches the workflow to account_based_orderflow' do
      expect( @ib.workflow_state ).to eq 'account_based_orderflow'
    end

    it 'keeps the open orders in the accounts' do
      expect( account.orders ).to be_an Array
      expect( account.orders ).to all( be_a IB::Order )
    end
  end

  describe '#request_open_orders' do
    before(:all){ @orders =  @ib.request_open_orders }

    it 'is aliased as update_orders' do
      expect( @ib.method(:update_orders) ).to eq @ib.method(:request_open_orders)
    end

    it 'files every order which TWS announces' do
      messages =  @ib.received[:OpenOrder]
      expect( messages ).not_to be_empty
      messages.each do |msg|
        owner = @ib.clients.detect{|a| a.account == msg.order.account }
        expect( owner ).to be_a IB::Account
        expect( owner.orders.map(&:perm_id) ).to include msg.order.perm_id
      end
    end

    it 'does not mix the orders of the accounts' do
      @ib.clients.each do |client|
        client.orders.each do |order|
          expect( order.account ).to eq client.account
        end
      end
    end

    it 'assigns the contract to the order and back' do
      order =  account.orders.detect{|o| o.contract &.con_id.to_i > 0 }
      skip 'no order with a contract present' unless order
      expect( order.contract ).to be_a IB::Contract
      expect( account.contracts ).to include order.contract
      expect( order.contract.orders.map(&:local_id) ).to include order.local_id
    end

    it 'records the state which TWS reports for the order' do
      order =  account.orders.first
      skip 'no open order present' unless order
      expect( order.order_state ).to be_a IB::OrderState
      expect( order.order_state.status ).to be_a String
    end

    it 'drops the local order-records before requesting them anew' do
      ghost =  filed_order( local_id: 990_099 )
      account.orders << ghost
      @ib.request_open_orders
      expect( account.orders ).not_to include ghost
    end
  end

  describe 'the OrderStatus-branch' do
    before(:each) do
      @order =  filed_order
      account.orders << @order
    end

    after(:each){ account.orders.delete(@order) }

    it 'appends a state which the order does not have yet' do
      deliver_message status_message( local_id: @order.local_id, status: 'PendingCancel' )
      expect( @order.order_states.map(&:status) ).to eq ['Submitted', 'PendingCancel']
    end

    it 'does not repeat a state the order already has' do
      2.times{ deliver_message status_message( local_id: @order.local_id, status: 'PendingCancel' ) }
      expect( @order.order_states.map(&:status) ).to eq ['Submitted', 'PendingCancel']
    end

    it 'falls back to the perm_id if no local_id is given' do
      @order.order_states.last.local_id = nil
      deliver_message status_message( perm_id: @order.perm_id, status: 'PendingCancel' )
      expect( @order.order_states.map(&:status) ).to include 'PendingCancel'
    end

    it 'warns about a state which cannot be assigned' do
      deliver_message status_message( local_id: 990_999, status: 'Cancelled' )
      should_log /Order State not assigned/
    end

    it 'keeps the states of an order which is not submitted anymore' do
      pending 'update_order_dependent_object uses LocateOrder, whose default status filter hides the orders which are already cancelled or filled'
      @order.order_states.last.status = 'Cancelled'
      deliver_message status_message( local_id: @order.local_id, status: 'Inactive' )
      expect( @order.order_states.map(&:status) ).to include 'Inactive'
    end
  end

  describe 'the ExecutionData-branch' do
    before(:each) do
      @order =  filed_order
      account.orders << @order
    end

    after(:each) do
      account.orders.delete(@order)
      account.portfolio_values.delete_if{|pv| pv.contract == synthetic_contract }
    end

    it 'collects the executions at the order' do
      deliver_message execution_message( @order, cumulative_quantity: 40 )
      expect( @order.executions ).to be_an Array
      expect( @order.executions.size ).to eq 1
      expect( @order.executions.first.cumulative_quantity.to_i ).to eq 40
    end

    it 'does not fill an order which is partially executed' do
      deliver_message execution_message( @order, cumulative_quantity: 40 )
      expect( @order.order_states.map(&:status) ).to eq ['Submitted']
      expect( account.portfolio_values.map(&:contract) ).not_to include synthetic_contract
    end

    it 'marks a fully executed order as filled' do
      deliver_message execution_message( @order, cumulative_quantity: 100 )
      expect( @order.order_states.map(&:status) ).to eq ['Submitted', 'Filled']
    end

    it 'updates the portfolio-value of the account' do
      deliver_message execution_message( @order, cumulative_quantity: 100 )
      position =  account.portfolio_values.detect{|pv| pv.contract == synthetic_contract }
      expect( position ).to be_a IB::PortfolioValue
      expect( position.position.to_i ).to eq 100
    end

    it 'sells reduce the position' do
      @order.action = :sell
      deliver_message execution_message( @order, cumulative_quantity: 100 )
      position =  account.portfolio_values.detect{|pv| pv.contract == synthetic_contract }
      expect( position.position.to_i ).to eq(-100 )
    end

    it 'announces the executions of the account' do
      deliver_message execution_message( @order, cumulative_quantity: 100 )
      should_log /Execution completed/
    end

    it 'warns about an execution which cannot be assigned' do
      deliver_message IB::Messages::Incoming::ExecutionData.new(
        request_id: 0,
        execution: { local_id: 990_999, exec_id: 'test-execution', account_name: ACCOUNT,
                     quantity: 100, price: 1, cumulative_quantity: 100,
                     perm_id: 990_999 },
        contract: { con_id: 471_100_002, symbol: 'TEST2' } )
      should_log /Execution-Record not assigned/
    end
  end

  describe 'the CommissionReport-branch' do
    it 'announces the report' do
      deliver_message IB::Messages::Incoming::CommissionReport.new(
        commission: 1.5, realized_pnl: -3.25, exec_id: 'test-execution' )
      should_log /CommissionReport.*test-execution/
    end
  end
end
