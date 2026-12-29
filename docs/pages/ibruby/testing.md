---
title: The Test Suite
tags: [getting_started]
keywords: testing, rspec, spec.yml, contributing
last_updated: December 29, 2026
summary: "How the gem's own RSpec suite is configured and run, and what it does to the account it runs against."
sidebar: ibruby_sidebar
permalink: testing.html
folder: ibruby
---

The gem carries its own RSpec suite in the `spec/` directory: 68 files, covering the message codecs, the models, the contract builders, the plugins and the order path. It is an **integration** suite -- most of it is written against a running Gateway or TWS, and the examples under `spec/ib/orders` place and cancel orders.

## Configuration

Everything the suite needs is read from `spec/spec.yml`:

| Key | Meaning |
| --- | ------- |
| `connection: :host`, `:port` | the trading application to connect to, `127.0.0.1:4002` by default |
| `connection: :client_id` | a client id which is free during the run |
| `connection: :account` | one of your account ids; it has to be set even for a single account |
| `connection: :base_currency` | currency the account expectations are written in |
| `connection: :market_data` | `true` enables the examples which need a market-data subscription |
| `contract_connection` | a second application for the contract specs, e.g. a TWS while the first is a Gateway |
| `stock` | the sample contract which many examples request from the TWS |

{% include warning.html content="Point `spec.yml` at a paper-trading account. `spec/ib/orders` sends real orders and cancels them again, and `spec/ib/integration` reads whatever the account it is given actually holds." %}

## Running

```
$ bundle exec rake spec                                        # everything
$ bundle exec rspec spec/ib/protobuf_spec.rb                   # one file
$ bundle exec rspec --exclude-pattern 'spec/ib/orders/**/*_spec.rb'
$ bundle exec guard                                            # continuous
```

`rspec` also works without `bundle exec` when the gem and its development dependencies are installed globally.

The suite needs the trading application of `spec.yml` to be running; examples which cannot reach it fail rather than skip. The files which need a connection of their own call the helper `establish_connection` (defined in `spec/main_helper.rb`), which also loads the plugins that file exercises.

{% include note.html content="One connecting spec file per process: a second `establish_connection` inside the same rspec run makes the plugin `require` return `false`, and every example of that file then dies on `Could not load Plugin`. Loop over the files instead of passing them in one run." %}

```
$ for f in spec/ib/plugins/*_spec.rb; do bundle exec rspec "$f"; done
```

## Layout

| Directory | Covers |
| --------- | ------ |
| `spec/ib/messages` | the encoders and decoders of single messages, no connection |
| `spec/ib/models` | contracts, orders, order states as Ruby objects, no connection |
| `spec/ib/contracts` | contract resolution, spreads and option chains against the TWS |
| `spec/ib/orders` | the order path: prototypes, placement, conditions, cancellation |
| `spec/ib/plugins` | one file per plugin, each with its own connection |
| `spec/ib/integration` | end-to-end runs over several plugins |
| `spec/*_spec.rb` | connection, message classes, protobuf layer, the symbols of `IB::Symbols` |

See also [Interactive Console](console.html) for trying the same calls by hand.
