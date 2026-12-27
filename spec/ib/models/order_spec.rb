require "spec_helper"

RSpec.describe IB::Order do
  describe "string representations" do
    it "aliases #to_s to #to_human" do
      order = IB::Order.new(action: :buy, total_quantity: 100)

      expect(order.to_s).to eq(order.to_human)
    end
  end
end
