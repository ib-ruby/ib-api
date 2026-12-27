require 'main_helper'

module OutgoingSpecHelper
  def self.included(base)
    base.extend ClassMethods
  end

  module ClassMethods
    def stub_server_version(version)
      before do
        connection = double(server_version: version)
        allow(IB::Connection).to receive(:current).and_return(connection)
      end
    end
  end

  def stock(attributes = {})
    IB::Stock.new({
      symbol: 'MSFT',
      currency: 'USD',
      exchange: 'SMART',
      primary_exchange: 'NASDAQ'
    }.merge(attributes))
  end

  def option(attributes = {})
    IB::Option.new({
      symbol: 'MSFT',
      currency: 'USD',
      exchange: 'SMART',
      expiry: '20270115',
      strike: 500,
      right: :call,
      multiplier: 100,
      trading_class: 'MSFT'
    }.merge(attributes))
  end

  def bag
    IB::Bag.new(
      symbol: 'MSFT combo',
      currency: 'USD',
      exchange: 'SMART',
      combo_legs: [
        IB::ComboLeg.new(con_id: 273567, ratio: 1, side: :buy, exchange: 'SMART'),
        IB::ComboLeg.new(con_id: 274165, ratio: 1, side: :sell, exchange: 'SMART')
      ]
    )
  end
end

RSpec.configure do |config|
  config.include OutgoingSpecHelper
end
