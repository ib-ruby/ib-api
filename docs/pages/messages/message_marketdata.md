---
title: Request Market-Data
tags: [message]
keywords: messages
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: message_marketdata.html
folder: messages
---

### The Basics

Market data is requested with the `:RequestMarketData` message:

```ruby
> ib = IB::Connection.current
> ib.send_message :RequestMarketData, contract: IB::Symbols::Stocks.wfc, snapshot: true
 => 4217
> ib.send_message :RequestMarketData, contract: IB::Symbols::Stocks.wfc, tick_list: [106, 107]
```

The message takes `contract:`, `tick_list:`, `snapshot:`, `regulatory_snapshot:` and `mkt_data_options:`, plus any of the request-id keys described in [Request-ID](message_request_id.html). The return value is the id under which the ticks arrive.

`tick_list:` selects generic ticks. An Array is joined with commas, so both forms are equivalent; omitting it subscribes to the standard ticks only.

```ruby
> IB::Protobuf::Requests.fields(:request_market_data, contract: IB::Symbols::Stocks.wfc,
                                tick_list: [106, 107], snapshot: true)
 => {reqId: 7569,
     contract: <Protobuf::Contract: conId: 5110, symbol: "WFC", secType: "STK", exchange: "SMART", currency: "USD", comboLegs: []>,
     snapshot: true,
     regulatorySnapshot: false,
     marketDataOptions: {},
     genericTickList: "106,107"}
```

`snapshot: true` requests a single sample and cancels the subscription afterwards. Do not specify a `tick_list:` together with it. `regulatory_snapshot: true` requests the regulatory snapshot of US stocks instead, which is billed per request. The most significant tick groups are:

| tick group | content | tick-types received |
|------------|---------|---------------------|
| 100 | Option volume (stocks) | 29, 30 |
| 101 | Option open interest (stocks) | 27, 28 |
| 104 | Historical volatility | 23 |
| 105 | Average option volume | |
| 106 | Option implied volatility | 24 |
| 107 | Close implied volatility | |
| 162 | Index future premium | 31 |
| 165 | Miscellaneous stats | 15 - 21 |
| 225 | Auction values | 34, 35, 36 |
| 233 | RTVolume | 48 |
| 236 | Shortable inventory | 46 |
| 258 | Fundamental ratios | 47 |
| 411 | Realtime historical volatility | 58 |

The complete list is commented in [lib/ib/messages/outgoing/request_market_data.rb](https://github.com/ib-ruby/ib-api/blob/protobuf-api/lib/ib/messages/outgoing/request_market_data.rb), the meaning of the tick-types in the [IB tick type reference](https://interactivebrokers.github.io/tws-api/tick_types.html).

Subscription is cancelled with `:CancelMarketData`, which only takes the id:

```ruby
> ib.send_message :CancelMarketData, id: 4217
 => 4217
```

### Verbose solution using :send_message and :subscribe

The example directory contains a simple [market-data script](https://github.com/ib-ruby/ib-examples/blob/main/contract/market_data). It follows the paradigm of **_IB-Ruby_**: send messages and respond to what arrives.

```ruby
ib = IB::Connection.new
ib.activate_plugin :symbols, :verify
ib.try_connection!

contracts = [IB::Symbols::Futures.mini_dax,
             IB::Stock.new(symbol: :sie, currency: :eur)].map { |y| y.verify.first }

subscription = ib.subscribe(:TickPrice, :TickSize, :TickString) do |msg|
  puts contracts.find { |x| x.con_id == msg.ticker_id }.symbol + ": " + msg.to_human
end

contracts.each do |c|
  ib.send_message :RequestMarketData, id: c.con_id, contract: c
end

STDIN.gets  # press a key to finish the script
contracts.each { |c| ib.send_message :CancelMarketData, id: c.con_id }
ib.unsubscribe subscription
```

Here the `con_id` serves as the request-id, which is how the ticks are mapped back to their contract. Any other id works as well, as long as it is unique per contract.

### The market-price plugin

Fetching the current price of an asset is a common task. **_IB-Ruby_** provides a plugin which sends a snapshot request and stores the result in the `bars` and `misc` attributes of the `IB::Contract` used.

```ruby
ib = IB::Connection.new
ib.activate_plugin 'market-price'
ib.try_connection!

s = IB::Stock.new symbol: 'FMG', currency: :aud
s.market_price => 0.2197e2
s.bars  => [{:bid=>0.2197e2, :ask=>0.2198e2, :close=>0.2159e2, :last=>0.2197e2}]
s.misc  => {:delayed=>0.2197e2}
```

`bars` holds the raw ticks of every call as a Hash, `misc` remembers whether the price came in delayed or in realtime.
More details in [Market Price](market_price.html).
