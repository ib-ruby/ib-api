---
title: Get Market Prices
tags: [contract]
keywords: contracts, verify
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: market_price.html
folder: contract
---
<div class="bs-callout bs-callout-info">
To use the <em>market_price</em> feature, activate the  <em>market-price</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :market_price   # '_' is mapped to '-', so plugins/ib/market-price.rb is loaded
</pre>

in your scripts.
</div>
{% include tip.html content= "See also [Request Market-Data](message_marketdata.html)" %}
### Basics
The `market-price` plugin provides a handy `market_price` method for `IB::Contract`, easing the process of collecting
market price data from the _TWS_.

```ruby
def market_price delayed: true, thread: false, no_error: false
```

Basically `contract.market_price` combines sending a `:RequestMarketData`-Message, collecting the
TickType-Responses and returning the evaluated data. The results can be further customized in a block.

```ruby
 zn =  Symbols::Futures.zn
 zn.market_price       => 132.78125
 zn.bars               => [{bid: 132.765625, ask: 132.78125, last: 132.78125, close: 132.859375}]
 zn.misc               => {realtime: 132.78125}

 zn.market_price{|y| y[:close]}
 => 132.859375
```
Without a block the `:last`-price is returned, if present. Otherwise the average of `:bid` and `:ask`.
If this fails too, the `:close`-price is returned.

The raw ticks are stored as a plain Hash in the `bars`-property of the contract, the evaluated price
is kept in `misc`, keyed by `:realtime` or by `:delayed`.

### Snapshot, delayed and frozen Data

Market data subscriptions are expensive and in many cases not needed. For most contracts,
the _TWS-API_ offers delayed data as well, which can be accessed without a subscription.

If no marketdata subscription is detected, `market_price` automatically switches to delayed data.
This behaviour is controlled by the parameter `delayed:`

``` ruby
# assuming market data for stocks trading in singapore are not subscribed

 ib.logger.level = Logger::DEBUG                 # to see the debug lines below

 c =  Stock.new symbol: :'C09', exchange: 'SGX', currency: 'SGD'
 c.market_price delayed: false
  D: Requested market data is not subscribed. Delayed market data is not enabled.
  E: <Stock: C09 SGD SGX> --> No marketdata permissions
   => nil

 c.market_price delayed: true
  D: Requested market data is not subscribed. Delayed market data is not enabled.
  D: <Stock: C09 SGD SGX> --> requesting delayed data
   => 7.67
 c.bars                => [{bid: 7.67, ask: 7.69, last: 7.67, close: 7.67}]
 c.misc                => {delayed: 7.67}
```

The _TWS_-alerts are logged at _debug_ level, the missing permission at _error_ level. As the logger
is configured for `Logger::INFO` by default, only the error line is printed unless the log-level is
lowered.

### Exercise

Assuming a watchlist `W20` containing 19 single stocks exists.

How can the market prices of all its contracts be fetched efficiently?
How to extend this to larger collections?

#### Creating the [Watchlist](watchlists.html)
```ruby
> symbols = %W( ANW  AEB  AED  AEG  AEH AER  HIVE AJRD AET  AMG  AFL  MITT  AGCO  A  AEM  ADC  AL  APD  AYR )
> IB::Symbols.allocate_collection :w20                               => IB::Symbols::W20
> symbols.each_with_index{ |s,i| IB::Symbols::W20.add_contract i, IB::Stock.new( symbol: s ) }
> IB::Symbols::W20.size                                              => 19
```


#### Sequential Access to Market Prices
The `IB::Symbols`-Enumerator yields `IB::Contract`s, so market prices can be fetched sequentially
by traversing the elements of the Enumerator.

```ruby
 # first filter invalid symbols via Contract.verify
 prices = IB::Symbols::W20.map {|s| s.verify.first &.market_price }
 => [nil, 24.97, nil, 4.73, nil, 59.0, nil, 48.35, nil, 165.93, 56.82, 4.2, 138.72, 137.54, 71.7, 69.77, 47.08, 298.28, nil]
 # symbols which the TWS does not know are returned as nil
> Symbols::W20.map( &:symbol ).zip( prices ).to_h
 => {"ANW"=>nil,  "AEB"=>24.97, "AED"=>nil,    "AEG"=>4.73, "AEH"=>nil,
     "AER"=>59.0, "HIVE"=>nil,  "AJRD"=>48.35, "AET"=>nil,  "AMG"=>165.93,
     "AFL"=>56.82,"MITT"=>4.2,  "AGCO"=>138.72,"A"=>137.54, "AEM"=>71.7,
     "ADC"=>69.77,"AL"=>47.08,  "APD"=>298.28, "AYR"=>nil}

```

In an experiment on a public holiday, it took **105 seconds**  to fetch the data for just 19  `IB::Contracts`. This is  not acceptable.


#### Asynchronous Access
The alternative approach: fire the `:RequestMarketData` messages for all contracts at once and wait
for the responses.

`market_price` has a threaded mode which does exactly this. With `thread: true` the method returns the
`Thread` which collects the data in background.

```ruby
 start = Time.now
 # the parameter no_error prevents interrupts in case a symbol does not exist
 threads = Symbols::W20.map{|x| x.market_price(thread: true, no_error: true )}
 threads.each( &:join )
 puts "elapsed Time: #{Time.now - start}"       # elapsed Time: 5.206946497
 Symbols::W20.map{ |s| [s.symbol , s.misc.values.first  ] }.to_h
 => {"ANW"=>nil,  "AEB"=>24.97, "AED"=>nil,    "AEG"=>4.73, "AEH"=>nil,
     "AER"=>59.0, "HIVE"=>nil,  "AJRD"=>48.35, "AET"=>nil,  "AMG"=>165.93,
     "AFL"=>56.82,"MITT"=>4.2,  "AGCO"=>138.72,"A"=>137.54, "AEM"=>71.7,
     "ADC"=>69.77,"AL"=>47.08,  "APD"=>298.28, "AYR"=>nil}

```
A considerable improvement.

In threaded mode the method _fires_ all `:RequestMarketData` messages at once and returns, while the
_TWS_ is still responding. Joining the threads waits for the responses.

The approach has the disadvantage that the thread itself has to be returned instead of a price. The
fetched market-prices are stored in `IB::Contract#misc`, the raw ticks are still present in
`IB::Contract#bars`.

{% include links.html %}
