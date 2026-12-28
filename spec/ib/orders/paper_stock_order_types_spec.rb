require "order_helper"
require "active_support/core_ext/time/zones"
require "active_support/core_ext/time/calculations"

RSpec.describe "Paper stock order type integration", :paper_integration do
  def eastern_time(offset_seconds = 3600)
    Time.use_zone("America/New_York") do
      (Time.now.in_time_zone + offset_seconds).strftime("%Y%m%d %H:%M:%S US/Eastern")
    end
  end

  before(:all) do
    establish_connection "managed-accounts"
    @ib = IB::Connection.current
    @ib.activate_plugin "order-prototypes"
    @account = @ib.clients.detect { |client| client.account == ACCOUNT }
    @contract = IB::Stock.new(symbol: SAMPLE.symbol, currency: "USD", exchange: "SMART").verify.first
    raise "Could not verify the paper stock contract" unless @contract&.con_id.to_i.positive?
    @order_ref = "ib-api-paper-stock-#{SecureRandom.hex(8)}"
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
        raise "Paper test orders were not cancelled" unless cleaned
      end
    ensure
      close_connection
    end
  end

  def preview(order)
    order.account = ACCOUNT
    order.tif = :day
    order.order_ref = @order_ref
    order.what_if = true
    order.local_id = nil
    local_id = @ib.place_order(order, @contract)
    message = @ib.wait_for(5) do
      @ib.received[:OpenOrder].any? { |item| item.order.local_id == local_id }
    end
    expect(message).to be(true), (@ib.received[:Alert] || []).map(&:to_human).join("\n")
    @ib.received[:OpenOrder].find { |item| item.order.local_id == local_id }.order
  end

  it "previews a discretionary order with its amount" do
    order = IB::Discretionary.order(action: :buy, size: 100, price: 1.0, dc: 0.1)
    placed = preview(order)

    expect(placed.discretionary_amount.to_d).to eq(0.1.to_d)
    expect(placed.what_if).to be(true)
  end

  it "previews an Adaptive algo order with its priority parameter" do
    order = IB::Adaptive.order(action: :buy, size: 100, price: 0.02)
    order.algo_params = { "adaptivePriority" => "Patient" }
    placed = preview(order)

    expect(placed.order_type).to eq(:limit)
    expect(placed.algo_strategy).to eq("Adaptive")
    expect(placed.algo_params).to include("adaptivePriority" => "Patient")
    expect(placed.what_if).to be(true)
  end


  def algo_preview(strategy, params, order_type: :market, price: nil)
    order = if order_type == :market
              IB::Market.order(action: :buy, size: 100)
            else
              IB::Limit.order(action: :buy, size: 100, price: price)
            end
    order.algo_strategy = strategy
    order.algo_params = params
    preview(order)
  end

  it "previews a VWAP algo order with its official parameters" do
    start_time = eastern_time
    end_time = eastern_time(7200)
    placed = algo_preview("Vwap", {
      "maxPctVol" => "0.3", "startTime" => start_time,
      "endTime" => end_time, "allowPastEndTime" => "0",
      "noTakeLiq" => "0", "speedUp" => "1"
    })

    expect(placed.algo_strategy).to eq("Vwap")
    expect(placed.algo_params).to include("maxPctVol" => "0.3", "speedUp" => "1")
    expect(placed.algo_params["startTime"]).to eq(start_time)
    expect(placed.what_if).to be(true)
  end

  it "previews a TWAP algo order with its official scheduling parameters" do
    start_time = eastern_time
    placed = algo_preview("Twap", {
      "startTime" => start_time, "endTime" => eastern_time(7200),
      "allowPastEndTime" => "0", "catchUp" => "0"
    }, order_type: :limit, price: 1.0)

    expect(placed.algo_strategy).to eq("Twap")
    expect(placed.algo_params).to include("catchUp" => "0")
    expect(placed.algo_params["startTime"]).to eq(start_time)
    expect(placed.what_if).to be(true)
  end

  it "previews a DarkIce algo order with its official parameters" do
    start_time = eastern_time
    end_time = eastern_time(7200)
    placed = algo_preview("DarkIce", {
      "displaySize" => "100", "startTime" => start_time,
      "endTime" => end_time, "allowPastEndTime" => "1"
    })

    expect(placed.algo_strategy).to eq("DarkIce")
    expect(placed.algo_params).to include("displaySize" => "100")
    expect(placed.algo_params["startTime"]).to eq(start_time)
    expect(placed.what_if).to be(true)
  end

  def condition_preview(condition)
    order = IB::Limit.order(action: :buy, size: 100, price: 1.0,
                            conditions: [condition], conditions_cancel_order: true,
                            conditions_ignore_rth: true)
    preview(order)
  end

  it "preserves a time condition in a what-if order" do
    time = eastern_time
    condition = IB::TimeCondition.new(time: time, operator: ">=", conjunction_connection: :or)
    placed = condition_preview(condition)

    expect(placed.conditions.map(&:class)).to eq([IB::TimeCondition])
    expect(placed.conditions.first.time).to eq(time)
    expect(placed.conditions.first.conjunction_connection).to eq(:or)
    expect(placed.conditions_cancel_order).to be(true)
  end

  it "preserves an execution condition and its contract in a what-if order" do
    condition = IB::ExecutionCondition.new(contract: @contract)
    placed = condition_preview(condition)

    expect(placed.conditions.map(&:class)).to eq([IB::ExecutionCondition])
    expect(placed.conditions.first.contract.symbol).to eq("GE")
    expect(placed.conditions.first.contract.sec_type).to eq(:stock)
    expect(placed.conditions.first.contract.exchange).to eq("NYSE")
  end

  it "preserves a volume condition in a what-if order" do
    condition = IB::VolumeCondition.new(contract: @contract, volume: 1000, operator: ">=")
    placed = condition_preview(condition)

    expect(placed.conditions.map(&:class)).to eq([IB::VolumeCondition])
    expect(placed.conditions.first.volume).to eq(1000)
    expect(placed.conditions.first.contract.con_id).to eq(@contract.con_id)
  end

  it "preserves a percent-change condition in a what-if order" do
    condition = IB::PercentChangeCondition.new(contract: @contract, percent_change: 5.5, operator: ">=")
    placed = condition_preview(condition)

    expect(placed.conditions.map(&:class)).to eq([IB::PercentChangeCondition])
    expect(placed.conditions.first.percent_change.to_d).to eq(5.5.to_d)
    expect(placed.conditions.first.contract.con_id).to eq(@contract.con_id)
  end
end
