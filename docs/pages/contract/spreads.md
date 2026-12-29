---
title: Spread Prototypes
tags: [spreads]
keywords: spreads, strangle, straddle. vertical, butterfly
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: spreads.html
folder: contract
---
<div class="bs-callout bs-callout-info">
To use <em>Spread Prototypes</em>, activate the <em>spread-prototypes</em> plugin
<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin 'spread-prototypes'
</pre>
</div>

{% include tip.html content="`activate_plugin` replaces `_` by `-` and loads `plugins/ib/<name>.rb`, so `:spread_prototypes` and `'spread-prototypes'` address the same plugin." %}

As for [Order-Prototypes](order_prototypes.html) `Spread-Prototypes` are provided to ease the definition of *complex-positions*. `Spread-Prototypes` are designed to automate the creation of `IB::Spread`-Contracts.

Every prototype provides two entry points:

* `build` starts from an **underlying** (Index, Future, Stock) and expects all attributes to be specified,
* `fabricate` starts from a **master contract**, one leg which is already known, and derives the remaining legs from it.

## Spreads

An `IB::Spread` is an ordinary contract which carries its legs. `IB::Spread` provides `add_leg` and
`remove_leg`, to be used – for example – to compose a position by hand:

```ruby
ib =  IB::Connection.new
ib.activate_plugin :spread_prototypes, :advanced_account, :process_orders, :order_prototypes

account =  ib.clients.first         # use the first account
o1 = IB::Option.new( symbol: 'ENR', exchange: 'EUREX', currency: 'EUR',
                     strike: 27, expiry: 202701, right: :put )
o2 = o1.merge expiry: 202703        ## use o1 as template

s =  IB::Spread.new symbol: 'ENR', exchange: 'EUREX', currency: 'EUR'
s.add_leg o1.verify.first, action: :buy    # legs must carry a valid con_id
s.add_leg o2.verify.first, action: :sell
s.legs.map(&:to_human)
  => ["<Option: ENR 20270115 put 27.0 EUREX EUR>", "<Option: ENR 20270319 put 27.0 EUREX EUR>"]
s.combo_legs.map(&:to_human)
  => ["<ComboLeg: buy 1 con_id 700720068 at EUREX>",
      "<ComboLeg: sell 1 con_id 702590621 at EUREX>"]
```
`add_leg` takes the contract as first argument and the leg parameters (`action:`, `ratio:`, `weight:`)
as keywords; the contract is appended to `legs`, the corresponding `IB::ComboLeg` to `combo_legs`,
and the spread description is extended. Both methods return the spread, so calls can be chained.
A leg is removed by contract or by position in the `legs`-array:

```ruby
s.remove_leg o2        # or s.remove_leg 1
```
The margin and commission impact of such a combo can be inspected before it is traded:

```ruby
account.preview order: Limit.order( action: :buy, size: 10, price: 3.5 ), contract: s
 => {   :init_margin => 0.1807873e5,
       :maint_margin => 0.1511598e5,
   :equity_with_loan => 0.102879439e7,
         :commission => 0.22e2,
:commission_currency => "EUR",
            :warning => ""  }
```

## Straddle
`IB::Straddle` simplifies the construction of this Combo

```ruby
ib =  IB::Connection.new
ib.activate_plugin :spread_prototypes, :symbols
spxw = IB::Straddle.fabricate IB::Symbols::Options.spxw.merge( right: :put,
                                                               strike: 5500, expiry: 202701 )
spxw.to_human
   => "<Straddle SPX(5500.0)[Jan 2027]>"
spxw.legs.map(&:to_human)
   => ["<Option: SPX 20270115 put 5500.0 SMART USD>",
       "<Option: SPX 20270115 call 5500.0 SMART USD>"]
```
The master option is passed as the only positional argument; its right is simply flipped to build
the second leg. `build` starts from the underlying instead:

```ruby
spy =  IB::Straddle.build from: IB::Symbols::Index.spx,
                          strike: 5500,
                          expiry: 202701
spy.to_human
   => "<Straddle SPX(5500.0)[Jan 2027]>"
```
`trading_class:` and `multiplier:` are optional; a `from:` which is already an `IB::Option` is
handled like the fabricate-call, `expiry:` defaults to `IB::Option.next_expiry`.

`IB::Straddle.fabricate` and `IB::Straddle.build` create `IB::Spread`-Contract objects which can be
used in [Watchlists](watchlists.html) or placed as any other contract
```ruby
the_order =  Limit.order size: 3, action: :sell, price: 245
ib.clients.first.place order: the_order, contract: spy
 ```

## Strangle

`IB::Strangle` simplifies the definition of Strangles. An underlying is required (Index, Future, Stock).
Compared to `IB::Straddle` the strike is split into `:p` and `:c`

```ruby
the_strangle = IB::Strangle.build from: IB::Symbols::Index.stoxx,
                                  c: 5000, p: 4800,
                                  expiry: 202701
the_strangle.to_human
 => "<Strangle ESTX50(4800.0,5000.0)[Jan 2027]>"
 ```
`p:` is the strike of the put leg, `c:` the strike of the call leg; the description lists them in
that order.

## Calendar

Calendar spreads are built either from an underlying, using strike, front- and back-month, or »in
situ« from a master option. **The front month is bought, the back month is sold.**

```ruby
calendar =  IB::Calendar.build from: IB::Symbols::Index.stoxx, strike: 3000,
                               front: 202701, back: 202704,
                               trading_class: 'OESX'
calendar.to_human
 => "<Calendar ESTX50 put(3000.0) [1:Jan 2027|+|-1:Apr 2027]>"
```
So the sample above is a put Calendar-Spread: long the January, short the April expiration. `right:`
defaults to `:put`. Alternatively the spread may be defined relative to a master-option, which is
passed as the first positional argument together with the expiry of the other leg:

```ruby
master =  calendar.legs.first                       # the front-option
m_calendar =  IB::Calendar.fabricate master, 202704
m_calendar.to_human
  => "<Calendar ESTX50 put(3000.0) [1:Jan 2027|+|-1:Apr 2027]>"
m_calendar.combo_legs == calendar.combo_legs        => true
```
`fabricate` always buys the master leg and sells the other one.

### Rolling of Futures

In __fabricate-mode__ the Calendar-Spread can be used to roll futures. The second argument may be a
relative distance (`'3m'`, `'2w'`), which is resolved against the expiry of the master leg by
`IB::Spread.transform_distance`:

```ruby
calendar =  IB::Calendar.fabricate IB::Symbols::Futures.es.merge( expiry: 202703 ), '3m'
calendar.to_human
 => "<Calendar ES Future [1:Mar 2027|+|-1:Jun 2027]>"
```
This buys the March and sells the June expiration, which is what rolling a **short** futures
position means. To roll a **long** position, the contract of the target month has to be passed as
master, so that the month which is held ends up on the sell side – the distance becomes negative:

```ruby
es =  IB::Calendar.fabricate IB::Symbols::Futures.es.merge( expiry: 202706 ), '-3m'
es.to_human
 => "<Calendar ES Future [1:Jun 2027|+|-1:Mar 2027]>"
```

## Vertical

Verticals are defined straightforward

```ruby
# using build
the_v =  IB::Vertical.build from: IB::Symbols::Index.stoxx, buy: 3200, sell: 3000,
                            right: :put, expiry: 202701
the_v.to_human
  => "<Vertical ESTX50 put(-1 :3000.0 |+|1 :3200.0 )[Jan 2027]>"

# or in fabricate-mode: the master option is positional, the strike of the other leg is a keyword
new_v =  IB::Vertical.fabricate the_v.legs.first, buy: 2400
new_v.to_human
  => "<Vertical ESTX50 put(-1 :3000.0 |+|1 :2400.0 )[Jan 2027]>"
```
`buy:` and `sell:` are the strikes of the respective legs. In fabricate-mode the strike which is not
specified is taken from the master option; `expiry:` and `right:` default to `IB::Future.next_expiry`
resp. `:put`.

## Stock Spreads

Stock spreads are combined _buy_ and _sell_ orders on US stocks.

They can only be fabricated, from symbols or from contracts:

```ruby
the_bag =  IB::StockSpread.fabricate 'MSFT', 'WFC', ratio: [1, -8]
# or
msft =  IB::Stock.new( symbol: :msft )
wfc  =  IB::Stock.new( symbol: :wfc )
the_bag =  IB::StockSpread.fabricate msft, wfc, ratio: [1, -8]

the_bag.to_human
 => "<StockSpread MSFT:1 , WFC:-8 (USD )>"
the_bag.symbol
 => "MSFT,WFC"
the_bag.market_price
 => 21.56
```
The sign of the ratio determines the action of the leg, its absolute value the weight. The symbol of
the combo is the alphabetical list of the underlying symbols.

Further attributes can be added through the fabrication process: they are merged into every leg, so
`IB::StockSpread.fabricate 'MSFT', 'WFC', ratio: [1, -8], exchange: 'NYSE'` sets the exchange of the
combo.

Stock spreads must be ordered with the `NonGuaranteed` flag set; fabrication sets `combo_params`
accordingly. On the order side use the `Combo` prototype for this purpose.
