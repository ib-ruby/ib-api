---
title: Jupyter Notebooks
tags: [getting_started, troubleshooting]
keywords: jupyter, notebook, iruby, ruby kernel, as_table
last_updated: December 26, 2026
summary: "Running ib-api from a Jupyter notebook with a Ruby kernel."
sidebar: ibruby_sidebar
permalink: notebook.html
folder: ibruby
---

Jupyter notebooks are a convenient way to look at data interactively, and `ib-api` prints well in them.

## The IRuby Project

The [IRuby project](https://github.com/SciRuby/iruby) provides the Ruby kernel for Jupyter and a short installation guide. In short: install Jupyter, install the `iruby` gem, register the kernel, and start the notebook server.

```
 $ gem install iruby
 $ iruby register
 $ iruby notebook
```

The browser then shows the current directory and notebooks can be created and run from there.

Notebooks use the normal Bundler environment of their directory. Put the setup into a `setup.rb` and require it from the first cell of every notebook:

```ruby
# ------------ setup.rb ---------------
require 'bundler/setup'
require 'ib-api'

C = IB::Connection.new host: 'localhost:4002'
C.activate_plugin :verify, :market_price, :eod, :symbols
C.received = true
C.try_connection!
```

{% include tip.html content="A ready-made init file is part of [ib-examples](https://github.com/ib-ruby/ib-examples/blob/main/lib/iruby_init.rb)." %}

## A Word of Caution

Notebooks pair code with prose, which makes them excellent for exploring a contract universe and for showing results to someone else. They are still not a substitute for tests: cells run in whatever order the reader presses them in, and state accumulates across runs. Develop the logic in `.rb` files with specs, and use the notebook to present what came out.

## Printing Objects

Every model object answers `as_table`, from the [terminal-table](https://github.com/tj/terminal-table) gem, and arrays of objects as well:

```ruby
> puts IB::Stock.new( symbol: 'GE' ).verify.first.as_table
┌───────┬────────┬────────┬──────────┬────────┬────────────┬───────────────┬───────┬────────┬──────────┐
│       │ symbol │ con_id │ exchange │ expiry │ multiplier │ trading-class │ right │ strike │ currency │
╞═══════╪════════╪════════╪══════════╪════════╪════════════╪═══════════════╪═══════╪════════╪══════════╡
│ Stock │ GE     │ 7516   │  SMART   │        │            │      GE       │       │        │   USD    │
└───────┴────────┴────────┴──────────┴────────┴────────────┴───────────────┴───────┴────────┴──────────┘
```

Nested objects are better read as text. `ContractDetails`, for instance, holds long lists that a table cannot show:

```ruby
> puts IB::Stock.new( symbol: 'GE' ).verify.first.contract_detail.to_human
<ContractDetails  GENERAL ELECTRIC CO, --> GE, /C/ Miscellaneous Manufactur, /I/ Industrial /SC/ Diversified Manufact Op,
 md_size_multiplier:100, min_tick:0.01, price_magnifier:1, sec_id-list:{:ISIN=>"US3696041033"},
 valid exchanges: SMART,AMEX,NYSE,CBOE,PHLX,ISE,CHX,ARCA,ISLAND,BEX,BATS,EDGEA,BYX,IEX,EDGX,PEARL,NYSENAT,MEMX,PSX;
 order types: ACT,AD,ADJUST,ALGO,ALLOC,AON,BASKET,COND,DARKONLY,DARKPOLL,DAY,DEACT,DIS,GAT,GTC,GTD,GTT,HID,ICE,IMB,IOC,LIT,LMT,
 LOC,MIDPX,MIT,MKT,MOC,MTL,NONALGO,OCA,OPG,PEGBENCH,POSTONLY,PRICECHK,REL,RPI,RTH,SCALE,STP,STPLMT,TRAIL,WHATIF >
```

{% include tip.html content="The tables in [inspect_portfolio.ipynb](https://github.com/ib-ruby/ib-examples/blob/main/account/inspect_portfolio.ipynb) show the same data as a portfolio report." %}
