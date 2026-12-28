require "order_helper"

RSpec.describe "Paper order type integration", :paper_integration do
  before(:all) do
    establish_connection "managed-accounts"
    @ib = IB::Connection.current
    @ib.activate_plugin "order-prototypes"
    @account = @ib.clients.detect { |client| client.account == ACCOUNT }
    @contract = IB::Forex.new(symbol: "EUR", exchange: "IDEALPRO", currency: "USD").verify.first
    raise "Could not verify the paper EUR/USD contract" unless @contract&.con_id.to_i.positive?
    @order_ref = "ib-api-paper-forex-#{SecureRandom.hex(8)}"
    @local_ids = []
    @foreign_orders = @account.orders.map(&:local_id)
  end

  after(:all) do
    begin
      if @ib&.connected?
        @ib.clear_received(:OpenOrder, :OpenOrderEnd)
        @ib.send_message(:RequestAllOpenOrders)
        raise "Could not fetch open orders for cleanup" unless @ib.wait_for(:OpenOrderEnd, 5)

        cleanup_ids = @ib.received[:OpenOrder].select { |message|
          message.order.order_ref == @order_ref || @local_ids.include?(message.order.local_id)
        }.map { |message| message.order.local_id }.uniq
        @ib.cancel_order(*cleanup_ids) unless cleanup_ids.empty?

        cleaned = @ib.wait_for(15) do
          @ib.clear_received(:OpenOrder, :OpenOrderEnd)
          @ib.send_message(:RequestAllOpenOrders)
          ended = @ib.wait_for(:OpenOrderEnd, 5)
          ended && @ib.received[:OpenOrder].none? { |message|
            message.order.order_ref == @order_ref || cleanup_ids.include?(message.order.local_id)
          }
        end
        unless cleaned
          remaining = @ib.received[:OpenOrder].select { |message|
            message.order.order_ref == @order_ref || cleanup_ids.include?(message.order.local_id)
          }.map { |message| [message.order.local_id, message.order.order_ref, message.order_state.status] }
          raise "Paper test orders were not cancelled: #{remaining.inspect}; alerts: #{@ib.received[:Alert].map(&:to_human).inspect}"
        end
      end
    ensure
      close_connection
    end
  end

  def place(order)
    order.account = ACCOUNT
    order.tif = :day
    order.order_ref = @order_ref
    placed = @account.place_order(order: order, contract: @contract, auto_adjust: false)
    @local_ids << placed.local_id
    placed
  end

  def cancel(placed)
    @account.cancel(order: placed)
    removed = @ib.wait_for(15) do
      @ib.clear_received(:OpenOrder, :OpenOrderEnd)
      @ib.send_message(:RequestAllOpenOrders)
      ended = @ib.wait_for(:OpenOrderEnd, 5)
      ended && @ib.received[:OpenOrder].none? { |message| message.order.local_id == placed.local_id }
    end
    expect(removed).to be(true), (@ib.received[:Alert] || []).map(&:to_human).join("\n")
  end

  it "places and cancels a one-unit off-market DAY limit order" do
    order = IB::Limit.order(action: :buy, size: 1, price: 0.01)
    placed = place(order)

    expect(placed.order_ref).to eq(@order_ref)
    expect(placed.account).to eq(ACCOUNT)
    expect(placed.tif).to eq(:day)
    expect(placed.total_quantity.to_d).to eq(1.to_d)
    expect(placed.status).to match(/Submitted|PreSubmitted/)

    cancel(placed)
    expect(@ib.received[:OpenOrder].map { |message| message.order.local_id }).to include(*@foreign_orders)
  end

  it "places a stop-limit order with both prices" do
    order = IB::StopLimit.order(action: :buy, size: 1, price: 0.02, stop_price: 0.01)
    placed = place(order)

    expect(placed.order_type).to eq(:stop_limit)
    expect(placed.limit_price.to_d).to eq(0.02.to_d)
    expect(placed.aux_price.to_d).to eq(0.01.to_d)
    expect(placed.tif).to eq(:day)

    cancel(placed)
  end

  it "fills a one-unit market order and returns its execution" do
    @ib.send_message(:RequestExecutions, account: ACCOUNT, client_id: @ib.client_id)
    order = IB::Market.order(action: :buy, size: 1)
    placed = place(order)

    filled = @ib.wait_for(30) do
      (@ib.received[:OrderStatus] || []).any? do |message|
        message.local_id == placed.local_id && message.status == "Filled"
      end
    end
    expect(filled).to be(true), (@ib.received[:Alert] || []).map(&:to_human).join("\n")

    execution = (@ib.received[:ExecutionData] || []).find do |message|
      message.execution.local_id == placed.local_id
    end
    expect(execution).not_to be_nil
    expect(execution.execution.quantity.to_d).to eq(1.to_d)
    expect(execution.execution.order_ref).to eq(@order_ref)
    expect(@account.orders.map(&:local_id)).to include(placed.local_id)
  end

  it "places an order with price and margin conditions" do
    price_condition = IB::PriceCondition.new(
      contract: @contract, price: 1.0, operator: ">=", trigger_method: :last
    )
    margin_condition = IB::MarginCondition.new(percent: 99, operator: ">=", conjunction_connection: :or)
    order = IB::Limit.order(action: :buy, size: 1, price: 0.02,
                            conditions: [price_condition, margin_condition],
                            conditions_cancel_order: true, conditions_ignore_rth: true)
    placed = place(order)

    expect(placed.conditions.map(&:class)).to contain_exactly(IB::PriceCondition, IB::MarginCondition)
    expect(placed.conditions.map(&:conjunction_connection)).to contain_exactly(:and, :or)
    expect(placed.conditions.map(&:operator)).to all(eq(">="))
    expect(placed.conditions_cancel_order).to be(true)
    expect(placed.conditions_ignore_rth).to be(true)

    cancel(placed)
  end
end
