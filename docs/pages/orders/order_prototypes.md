---
title: Order Prototypes
tags: [orders]
keywords: orders
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: order_prototypes.html
folder: order
---
<div class="bs-callout bs-callout-info">
To use the features described, activate the <em>order-prototypes</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin 'order-prototypes'
</pre>
</div>

Interactive Brokers offers a long list of order-types to its clients. There might be a reason for each of them, but it is hardly possible to know all of them. Even for a common order-type one has to think carefully about which attributes apply and which are required.

**_IB-Ruby_** provides <span class="label label-info">Order-Prototypes</span> to simplify this step. A prototype is a module which knows the defaults, the aliases and the required fields of one order-type and returns a ready `IB::Order`. Sending it is covered in [Placing Orders](order_placement.html).

## Common Use

A prototype builds the order by the class-method `order`, which takes keyword arguments only.

```ruby
ib =  IB::Connection.new
ib.activate_plugin :order_prototypes, :symbols
ib.try_connection!

ib.place_order Limit.order(size: 100, price: 450),  IB::Symbols::Stocks.msft
ib.place_order Adaptive.order(size: -100, price: 180), IB::Symbols::Stocks.sie
```

A negative `size` turns the order into a sell order, so the two calls above buy 100 Microsoft shares and sell 100 Siegen shares.

## List of Prototypes

 * `Market`,  `MarketIfTouched`, `MarketOnClose`, `MarketOnOpen`, `AtAuction`
 * `Limit`,  `Discretionary`, `Sweep2Fill`, `LimitIfTouched`, `LimitOnClose`, `LimitOnOpen`
 * `Adaptive`
 * `SimpleStop`, `StopLimit`, `StopProtected`, `TrailingStop`, `TrailingStopLimit`
 * `ForexLimit`
 * `Volatility`
 * `Combo`
 * `Pegged2Primary`, `Pegged2Market`, `Pegged2Stock`, `Pegged2Benchmark`

## Commandline autocomplete

`order` reports which field is missing and suggests the aliases, so an order can be built interactively.

```ruby
> o = Limit.order
IB::ArgumentError (IB::Limit.order -> A necessary field is missing: action: --> {"B"=>:buy, "S"=>:sell, "T"=>:short, "X"=>:short_exempt})

> o = Limit.order action: :buy
IB::ArgumentError (IB::Limit.order -> A necessary field is missing: total_quantity: --> also aliased as :size)

> o = Limit.order action: :buy, size: 100
IB::ArgumentError (IB::Limit.order -> A necessary field is missing: limit_price: --> also aliased as :price)

> o = Limit.order action: :buy, size: 100, price: 15
 => <Order: LMT GTC buy 100  @ 15 New /#/ from >
```

The order is complete now. `IB::Order#inspect` is aliased to `to_human`, so the console prints the order in one line: order-type, time-in-force, action, quantity, price, status, and the ids -- `/#/` stands for `local_id`/`perm_id`, both still unset. The attributes themselves carry the codes which are transmitted:

```ruby
> o.attributes.select { |k,_| [:order_type, :tif, :side, :total_quantity, :limit_price].include?(k) }
 => {tif: "GTC", order_type: "LMT", side: "B", total_quantity: 100, limit_price: 15}
```

`action` and `side` are two names for one attribute; `to_human` prints the symbol, the attribute hash the TWS-code.

Some prototypes need a choice instead of a single field:

```ruby
> TrailingStop.order size: 10, price: 40
IB::ArgumentError (IB::TrailingStop.order -> One of the alternative fields needs to be specified:
        :aux_price => Trailing distance in absolute terms, aliased as :trailing_amount or
        :trailing_percent => Trailing distance in relative terms)
```

## Summary and Parameters

Each prototype documents itself:

```ruby
> print Limit.summary
  A Limit order is an order to buy or sell at a specified price or better.
  The Limit order ensures that if the order fills, it will not fill at a price less favorable than
  your limit price, but it does not guarantee a fill.
  It appears in the orderbook.

> print Limit.parameters
Required : action --> {"B"=>:buy, "S"=>:sell, "T"=>:short, "X"=>:short_exempt}
         : total_quantity --> also aliased as :size
         : limit_price --> also aliased as :price
 ---------------
Optional : account --> Account(number) to trade on
 ---------------
```

## Special treatment of :size

`:size` is an alias for `:total_quantity`. As in real life, size may be a negative number. If `size` is given _without_ `:action`, its sign is taken as the intention, and the quantity is stored as an absolute value.

```ruby
> Limit.order( price: 34, size:  5)  => <Order: LMT GTC buy 5  @ 34 New /#/ from >
> Limit.order( price: 24, size: -5)  => <Order: LMT GTC sell 5  @ 24 New /#/ from >
```

A size of zero is rejected: `IB::Error: Size = 0 is not possible`.

## Aliases and Defaults

Prototypes only rename and complete the arguments of `IB::Order.new`; any other order-attribute is specified as usual.

| prototype | alias | default |
|-----------|-------|---------|
| all | `size:` --> `total_quantity:` | `tif: :good_till_cancelled` |
| `Limit` and its derivatives | `price:` --> `limit_price:` | `order_type: :limit` |
| `LimitIfTouched` | `trigger_price:` --> `aux_price:` | `order_type: :limit_if_touched` |
| `Discretionary` | `dc:` --> `discretionary_amount:` | as `Limit` |
| `Market` | | `tif: :day`, `order_type: "MKT"` |
| `SimpleStop` | | `order_type: :stop` |
| `Adaptive` | | as `Limit`, plus `algo_strategy: "Adaptive"` |

```ruby
> order = Limit.order price: 15, size: 100
> ib.place_order order, IB::Symbols::Stocks.wfc
 => 41                        # the local_id assigned to the order
```

Without an account the order is transmitted, but the server answers with an alert:

```
E: TWS Error 436: You must specify an allocation (either a single account, group, or profile).
```

The account is a normal order-attribute, so providing it is enough:

```ruby
> order = Limit.order size: 100, price: 15, account: 'DU167349'
> ib.place_order order, IB::Symbols::Stocks.wfc
 => 42
```

{% include note.html content= "`Connection#place_order` takes order and contract as positional arguments. Once the `advanced-account` plugin is loaded, `IB::Account#place_order` takes them as keywords and raises the alert above as `IB::SymbolError`: `account.place order: order, contract: contract`. See [Placing Orders (advanced)](order_workflow.html)." %}

## Examples

The example repository uses order-prototypes to demonstrate the placement-process:

* [place_limit_order](https://github.com/ib-ruby/ib-examples/tree/main/order/place_limit_order)
* [place_combo_order](https://github.com/ib-ruby/ib-examples/tree/main/order/place_combo_order)
* [place_butterfly_order](https://github.com/ib-ruby/ib-examples/tree/main/order/place_butterfly_order)
* [place_bracket_order](https://github.com/ib-ruby/ib-examples/tree/main/order/place_bracket_order)
