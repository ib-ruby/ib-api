require "ib-api"

IB::Connection.new(host: "localhost:1").activate_plugin "advanced-account"

RSpec.describe IB::Advanced do
  let(:account) do
    IB::Account.new(account: "DU123").tap do |value|
      value.orders << IB::Order.new(local_id: 42, perm_id: 123, order_ref: "integration-test",
                                    order_state: IB::OrderState.new(status: "Submitted"))
    end
  end

  it "locates orders by their string order reference" do
    expect(account.locate_order(order_ref: "integration-test").local_id).to eq(42)
  end

  it "does not confuse an order reference with a numeric id" do
    expect(account.locate_order(order_ref: "42")).to be_nil
  end
end
