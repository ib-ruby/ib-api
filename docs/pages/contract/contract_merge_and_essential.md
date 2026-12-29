---
title: Merge and Essential
tags: [contract]
keywords: contracts, essential, merge, attributes, persistence
last_updated: December 26, 2026
summary: "Two small methods that make contracts comparable and reusable."
sidebar: ibruby_sidebar
permalink: contract_merge_and_essential.html
folder: contract
---

A verified contract carries a lot of bookkeeping: timestamps of when it was loaded, the full `ContractDetails` answer, a `con_id` that only means something together with an exchange. Two methods strip that away -- one to compare and store a contract, one to derive a similar one.

## Contract#essential

`essential` returns a new contract of the same class, holding just the attributes that identify the instrument:

```ruby
> contract = IB::Stock.new( symbol: 'gm' ).verify.first
> contract.essential.attributes
  => {:sec_type=>:stock, :symbol=>"GM", :con_id=>524343518, :exchange=>"SMART", :right=>"",
      :currency=>"USD", :expiry=>"", :strike=>0.0, :local_symbol=>"GM", :last_trading_day=>"",
      :multiplier=>0, :primary_exchange=>"NYSE", :trading_class=>"GM", :description=>"GENERAL MOTORS CO"}
```

Everything else is dropped. String values are up-cased, so two contracts that differ only in spelling compare equal, and `description` is filled from `ContractDetails#long_name` when the contract itself does not carry one.

{% include note.html content="The link to the `ContractDetails` object is deliberately **not** maintained. An essential contract is a key, not a record; `min_tick`, `valid_exchanges` and the other details are gone. Call `verify` again when the details are needed." %}

The method exists so that contracts can be written to disk and compared:

* the `symbols` plugin stores watchlists as YAML of essential contracts;
* `Contract#==` compares by `con_id` when both sides have one, and otherwise attribute by attribute over the keys they share.

## Contract#merge

`merge` builds a new contract from the current one with the given attributes replaced. It is keyword-only.

```ruby
def merge **new_attributes
```

The point of `merge` rather than building a new contract from scratch is that everything already known is kept. A verified future keeps its `trading_class` and `multiplier` when only the expiry changes:

```ruby
> es = IB::Symbols::Futures.es.verify.first
> es.to_human
  => "<Future: ES 20260918 50 GLOBEX USD>"
> es.merge( expiry: 202612 ).to_human
  => "<Future: ES 202612 50 GLOBEX USD>"
```

Three attributes are always reset, because they belong to the original instrument rather than to the derived one: `con_id`, `local_symbol` and the `contract_detail` link. When `expiry:` is among the new attributes, `last_trading_day` is reset as well -- keeping the last trading day of the old contract would describe the wrong month.

`Stock#merge` additionally clears `trading_class` and `primary_exchange`. A verified stock carries the details of one listing, and changing its currency or symbol makes those details wrong rather than merely stale; clearing them lets a subsequent `verify` answer them afresh.

```ruby
> gm = IB::Stock.new( symbol: 'GM' ).verify.first
> gm.merge( currency: 'EUR' ).attributes.select { |k,_| [:symbol, :currency, :con_id, :trading_class, :primary_exchange].include?(k) }
  => {:symbol=>"GM", :currency=>"EUR", :con_id=>nil, :trading_class=>"", :primary_exchange=>""}
```

`Spread#essential` deviates from the contract version: a spread *is* its legs, so `essential` copies `legs` and `combo_legs` across too.

## Typical Use

The pattern throughout this documentation is: verify once, then derive.

```ruby
underlying  = IB::Symbols::Stocks.tsla.verify.first
front_month = underlying.merge expiry: IB::Option.next_expiry
next_month  = front_month.merge expiry: 202701
```

{% include tip.html content="Because `merge` resets the `con_id`, the derived contract has to be verified again before it is used for anything other than a request. See [Verify](Verify_contracts.html)." %}

{% include links.html %}
