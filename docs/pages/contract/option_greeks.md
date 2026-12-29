---
title: Option-Greeks
tags: [case-study, contract]
keywords: contract, option, greeks, implied volatility, delta, gamma
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: option_greeks.html
folder: contract
---

<div class="bs-callout bs-callout-info">
To use the features described below, activate the <em>greeks</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :greeks
ib.try_connection!
</pre>
</div>

## Requesting the Greeks

Market data for an option gives its price, not its greeks. The model greeks and the implied volatility are computed by the TWS and delivered as option-computation ticks, which a plain `market_price` request never subscribes to. That is what the `greeks` plugin asks for.

`Option#request_greeks` writes the answer into the `greek` property of the option and returns that `IB::OptionDetail` object.

```ruby
def request_greeks delayed: true, what: :model, thread: false
```

| Option | Default | Meaning |
| ------ | ------- | ------- |
| `delayed:` | `true` | Use the delayed data set. Set it to `false` when the account holds the real-time option subscription. |
| `what:` | `:model` | Which ticks to keep: `:model`, `:bid`, `:ask`, `:last`, `:bidask`, `:all`. The `OptionDetail` is filled from the model tick in every case; the other ticks only add bid/ask prices. |
| `thread:` | `false` | Return the running `Thread` instead of waiting for the result. |

The request costs about two seconds -- the TWS computes the values on demand -- so for a whole option chain the threaded mode matters:

```ruby
> cien = IB::Option.new( symbol: 'CIEN', strike: 50,
                         expiry: IB::Option.next_expiry,
                         right: :put, exchange: 'SMART' ).verify.first
> cien.to_human
  => "<Option: CIEN 20260718 put 50.0 SMART USD>"

> cien.request_greeks
  => #<IB::OptionDetail ...>
> puts cien.greek.to_human
  <  optionPrice: 1.70818, UnderlyingPrice: 52.95 impl.Vola: 0.386052 ; dividend: 0; Greeks::  delta:  -0.318621; gamma: 0.0470364, vega: 0.0733351; theta: -0.026878 >
```

## What Is in `Option#greek`

`IB::OptionDetail` holds the greeks (`delta`, `gamma`, `vega`, `theta`), the calculation inputs (`implied_volatility`, `under_price`, `option_price`, `pv_dividend`) and the observed prices (`close_price`, `bid_price`, `ask_price`), plus the timestamps of the last update.

Three predicates say how much of it actually arrived, because a delayed data set often answers prices only:

| Predicate | True when |
| --------- | --------- |
| `greeks?` | `delta`, `gamma`, `vega` are set |
| `prices?` | `implied_volatility`, `under_price`, `option_price` are set |
| `complete?` | every field, including `theta` and `pv_dividend`, is set |

`to_human` prints accordingly: all three blocks when complete, prices and greeks when partial, and `--` for a field that never arrived.

```ruby
> cien.greek.delta
  => -0.318621
> cien.greek.complete?
  => false
```

A chain is printed as a table, one row per option:

```ruby
> puts IB::Symbols::Options.aapl.atm_options.map(&:greek).as_table
┌─────────────────────┬───────┬────────────┬──────────┬───────┬───────┬───────┬───────┐
│ Greeks              │ price │ impl. vola │ dividend │ delta │ gamma │ vega  │ theta │
╞═════════════════════╪═══════╪════════════╪══════════╪═══════╪═══════╪═══════╪═══════╡
│ call AAPL 20260718  │ 12.40 │    24.17   │     0    │ 0.62  │ 0.02  │ 0.71  │ -0.05 │
│ put AAPL 20260718   │  9.85 │    24.31   │     0    │-0.38  │ 0.02  │ 0.69  │ -0.04 │
└─────────────────────┴───────┴────────────┴──────────┴───────┴───────┴───────┴───────┘
```

## Batch Processing

`thread: true` starts the request and hands back the thread. Collect the threads first, join them, then read the greeks:

```ruby
options = IB::Symbols::Options.aapl.atm_options( count: 5 )
threads = options.map { |o| o.request_greeks( thread: true ) }
threads.each(&:join)
options.each { |o| puts "#{o.to_human} #{o.greek&.delta}" }
```

{% include note.html content="`request_greeks` switches the market-data type of the connection with `:RequestMarketDataType`, so it interferes with a concurrent `market_price` request on the same connection. Run one kind of request at a time." %}
