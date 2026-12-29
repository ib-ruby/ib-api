require "main_helper"

IB::Connection.new(host: "localhost:1").activate_plugin "option-chain"

RSpec.describe IB::OptionChain do
  let(:host) do
    Class.new do
      include IB::OptionChain
    end.new
  end

  let(:groups) do
    [70, 72.5, 75, 77.5, 80].group_by { |strike| strike <=> 75 }
  end

  it "selects ITM puts above and OTM puts below the ATM strike" do
    expect(host.itm_strikes(groups, :put, 2)).to eq([77.5, 80])
    expect(host.otm_strikes(groups, :put, 2)).to eq([72.5, 70])
  end

  it "selects ITM calls below and OTM calls above the ATM strike" do
    expect(host.itm_strikes(groups, :call, 2)).to eq([72.5, 70])
    expect(host.otm_strikes(groups, :call, 2)).to eq([77.5, 80])
  end
end
