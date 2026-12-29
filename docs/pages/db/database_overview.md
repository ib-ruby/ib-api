---
title: Models and Persistence
tags: [db]
keywords: models, active model, persistence, csv, storage
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: database_overview.html
folder: db
---

Everything the TWS sends back is turned into a Ruby object before a script sees it. `ib-api` itself brings no database and no ORM -- it brings models, and a few plugins that know how to write their data to files.

## The Models

The classes live in `models/ib/` of the gem and are loaded by Zeitwerk.

| Model | Describes |
| ----- | --------- |
| `IB::Contract` and its subclasses `Stock`, `Option`, `Future`, `Index`, `Forex`, `CFD`, `Bag`, `Spread` | an instrument |
| `IB::ContractDetail` | what the TWS knows about an instrument: `long_name`, `min_tick`, `valid_exchanges`, `order_types` |
| `IB::Order` | an order, together with its `OrderState` history |
| `IB::OrderState` | one answer about an order, including the margin triples of a what-if order |
| `IB::Account` | an account; holds `account_values`, `portfolio_values`, `contracts`, `orders` |
| `IB::AccountValue` | one summary tag, in one currency |
| `IB::PortfolioValue` | one position, with its contract |
| `IB::Bar` | one OHLCV bar |
| `IB::OptionDetail` | greeks and the prices they were calculated from |
| `IB::Execution`, `IB::ComboLeg`, `IB::Underlying` | fills, spread legs, option underlyings |

They descend from `IB::Base`, which mixes in the ActiveModel modules -- `Validations`, `Callbacks`, `Serialization`, `Serializers::JSON`. That is what gives a contract its `attributes`, its `valid?` and its `to_json`, and why an unusable contract is refused before a message is ever sent.

There is no Active Record, no railtie and no connection to any database anywhere in the gem. Requiring `ib-api` inside a Rails application works, because ActiveModel is all the models ask for.

{% include note.html content="`save`, `new_record?`, `find`, `serialize` and the `belongs_to` / `has_many` declarations are defined on `IB::Base` as no-ops or plain accessors with an empty default -- `save` runs the validations and returns their result, `find` returns an empty array. They exist so that model code written against Active Record loads. They do not persist anything." %}

## Keeping Data Around

Three plugins write to files. None of them is required for the rest of the library to work.

### Historical bars as CSV

The `eod` plugin keeps the bars of a contract in memory (`contract.bars`) and can round-trip them through a file.

```ruby
> ge = IB::Stock.new( symbol: 'GE' ).verify.first
> ge.eod duration: '10 Y'
> ge.to_csv                          # writes GE.csv
> ge.to_csv file: 'data/ge-2016.csv'
> ge.from_csv file: 'data/ge-2016.csv'
```

The header is written from the attributes of the first bar -- `open`, `high`, `low`, `close`, `volume`, `wap`, `trades`, `time`; the `*_at` bookkeeping attributes are left out. `from_csv` assigns what the CSV file contains, so numbers come back as strings and compare with `to_f`. See [Historical Data](Historical_data.html).

### Executed orders per account

`order-store` appends one line per fully filled order to `clients/{account-id}.orders` as soon as the `CommissionReport` of one of its executions arrives. Activating the plugin installs that subscription; it also activates `process-orders`, because the order has to be tracked before it can be recognised again.

```ruby
ib.activate_plugin :process_orders, :order_store
IB::OrderStore.base_dir = '/srv/trading/orders'      # default: ./clients
```

```
# order_id | con_id | contract | strategy | order | commission | timestamp
[51] | 33191300 | Stock: TAP USD | manual | LMT GTC buy 100.0  @ 35.0 Filled #51/727847517 from 2000/DU403527 | 4.95 | 2026-12-26 14:22:07 +0100
```

### Watchlists as YAML

The `symbols` plugin stores each collection it is given as a YAML file of `essential` contracts, in the directory set by `IB::Symbols.set_origin` (`symbols/` in the gem by default). Reading and writing are implicit: referencing `IB::Symbols::W20` loads the file, `add_contract` and `remove_contract` write it back. See [Watchlists](watchlists.html).

## Serialising a Contract

For ad-hoc storage the models need no plugin. `essential` reduces a contract to its identifying attributes, and the result behaves like any hash-backed object:

```ruby
> contract = IB::Stock.new( symbol: 'TAP' ).verify.first.essential
> contract.to_json
  => "{\"sec_type\":\"stock\",\"symbol\":\"TAP\",\"con_id\":33191300,\"exchange\":\"SMART\"}"
> IB::Stock.new( JSON.parse( contract.to_json ) ).verify.first
```

{% include tip.html content="Round-tripping through `essential` keeps the identity of a contract and drops the `ContractDetails`. The stored form is a starting point for a request, not a replacement for verifying again. See [Merge and Essential](contract_merge_and_essential.html)." %}
