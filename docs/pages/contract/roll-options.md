---
title: Roll Options
tags: [spreads]
keywords: spreads, options
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: roll-options.html
folder: contract
---
<div class="bs-callout bs-callout-info">
To use the <em>Roll-method</em>, activate the <em>roll</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :roll
ib.try_connection!
</pre>
</div>

_Rolling_ an option means exchanging an option position against another strike and/or another
expiry, and doing so in a single combo order instead of two individual ones.

**`IB-Ruby`** provides a simple `Option#roll` method to accomplish that. It accepts the attributes of
the target option as keywords – `strike:` and/or `expiry:` – plus the shorthand `to:`, which is
resolved by `IB::Spread.transform_distance` and therefore understands relative distances such as
`'1m'` or `'2w'`:

```ruby
existing_option.roll to: '1m'         # the same strike, one month further
existing_option.roll expiry: 202702   # the same strike, a given expiry
existing_option.roll strike: 4800     # the same expiry, another strike
```

#### Prerequisites

An existing Option Contract.

```ruby
ib =  IB::Connection.new
ib.activate_plugin :roll, :verify, :symbols

existing_option =  IB::Symbols::Options.stoxx.merge( strike: 5000, right: :put,
                                                     expiry: 202701 ).verify.first
puts existing_option.to_human
  => "<Option: ESTX50 20270115 put 5000.0 EUREX EUR>"

```

#### Setup
Assuming an existing portfolio-position of that option (short put).

To roll this option to the next expiry

```ruby
roll_option =  existing_option.roll to: '1m'

puts roll_option.legs.as_table
┌────────┬────────┬───────────┬──────────┬──────────┬────────────┬───────────────┬───────┬────────┬──────────┐
│        │ symbol │ con_id    │ exchange │ expiry   │ multiplier │ trading-class │ right │ strike │ currency │
╞════════╪════════╪═══════════╪══════════╪══════════╪════════════╪═══════════════╪═══════╪════════╪══════════╡
│ Option │ ESTX50 │ 700720068 │  EUREX   │ 20270115 │     1      │     OESX      │  put  │ 5000.0 │   EUR    │
│ Option │ ESTX50 │ 702590621 │  EUREX   │ 20270219 │     1      │     OESX      │  put  │ 5000.0 │   EUR    │
└────────┴────────┴───────────┴──────────┴──────────┴────────────┴───────────────┴───────┴────────┴──────────┘

roll_option.combo_legs.map(&:to_human)
  => ["<ComboLeg: buy 1 con_id 700720068 at EUREX>",
      "<ComboLeg: sell 1 con_id 702590621 at EUREX>"]
```
The result is an `IB::Spread`:
 * the **existing** option is **bought** – this closes the short position,
 * the **target** option is **sold**.

`roll_option.to_human` and `roll_option.description` list both legs in that order. As a spread has no
attributes beyond symbol, exchange and currency, its own `as_table` mainly shows the (rather long)
description, so the legs are tabulated above. The `con_id` of the spread is a negative checksum
derived from its legs; it identifies the combo in the account reports.

A contract which is not yet verified is verified by `roll` itself, so `IB::Symbols::Options.stoxx.merge(
strike: 5000, right: :put ).roll to: '1m'` works as well. If the target cannot be verified, an
`IB::Error` is raised instead of a broken spread.

The same method is provided for futures by `Future#roll`. Note the opposite direction: a rolled
future **sells** the current and **buys** the target month, as here it is the long position which is
rolled by default.

```ruby
nq =  IB::Symbols::Futures.nq.merge( expiry: 202703 ).verify.first
t  =  nq.roll to: '3m'
t.legs.map(&:to_human)
  => ["<Future: NQ (20) 20270319 USD>", "<Future: NQ (20) 20270618 USD>"]
t.combo_legs.map(&:to_human)
  => ["<ComboLeg: sell 1 con_id 563947733 at CME>", "<ComboLeg: buy 1 con_id 637533450 at CME>"]
```

The complete example:

```ruby
ib =  IB::Connection.new
ib.activate_plugin :roll, :verify, :symbols, :process_orders, :advanced_account
ib.get_account_data   # populate portfolio_values

existing_option =  IB::Symbols::Options.stoxx.merge( strike: 5000, right: :put,
                                                     expiry: 202701 ).verify.first
roll_option =  existing_option.roll to: '1m'
ib.clients.each do | user |
   existing = user.portfolio_values.find do | pv |
         pv.contract.con_id == existing_option.con_id
      end
  unless existing.nil?
     user.place contract: roll_option,
                   order: Limit.order( action: :buy, size: existing.position.abs, price: -40  )
  end
end
```

**Notice:** The limit price always refers to the combo as a whole. If rolling an option leads to a
collection of premium – which is the usual case when a short position is rolled into a later expiry –
the spread is entered at a **negative** price: the `:buy` action then describes the direction of the
combo, while the negative price states that the account receives a credit for the transaction. A
positive price would mean paying a debit to get the roll executed.
