---
title: "The IB-Ruby Project"
keywords: homepage, ib-api, plugins
tags: [getting_started]
sidebar: ibruby_sidebar
permalink: index.html
summary: "Documentation of ib-api, the Ruby interface to the Interactive Brokers TWS and Gateway API."
---

{% include tip.html content= "These pages document [ib-api](https://github.com/ib-ruby/ib-api), the Ruby interface to the Interactive Brokers TWS and Gateway API." %}

**IB-Ruby** covers the everyday side of trading stocks and derivatives through [Interactive Brokers](https://www.interactivebrokers.com): quotes, historical data, option chains, account data and orders, with enough automation around them to run unattended.

Start at [Setup Ruby and Install the Software](Setup_Ruby_and_Install_the_Software.html) to install Ruby and the gem, and use the [Interactive Console](console.html) for the first experiments. [Introduction](ibruby_introduction.html) explains how the library is put together, [The Test Suite](testing.html) how the gem is tested against a live account.

## A Modular Library

The TWS API does many things: it streams news, quotes and bars, resolves contracts, loads option chains and, of course, places orders. A single interface should not carry all of that, so the gem does only the essentials and everything else is opt-in.

The centerpiece is [ib-api](https://github.com/ib-ruby/ib-api). It connects to the TWS or Gateway, exchanges messages and hands the answers to you:

```ruby
require 'ib-api'

ib = IB::Connection.new
ib.try_connection!
ib.send_message :RequestContractData, contract: IB::Stock.new( symbol: 'TAP' )
ib.wait_for :ContractDataEnd
```

Everything beyond that lives in [plugins](ibruby_plugins.html), which are activated per script:

```ruby
ib.activate_plugin :verify, :market_price
puts IB::Stock.new( symbol: 'TAP' ).verify.first.market_price
```

### Contracts

| Plugin | What it adds | Documented in |
| ------ | ------------ | ------------- |
| [verify](ibruby_plugins.html) | resolves a contract against the TWS | [Verify](Verify_contracts.html) |
| [symbols](ibruby_plugins.html) | predefined contracts and file-backed watchlists | [Watchlists](watchlists.html) |
| [market-price](ibruby_plugins.html) | the current price of a contract | [Market Price](market_price.html) |
| [eod](ibruby_plugins.html) | historical bars, with CSV round-tripping | [Historical Data](Historical_data.html) |
| [option-chain](ibruby_plugins.html) | chains and ATM/ITM/OTM selections | [Option-Chains](atm_options.html) |
| [greeks](ibruby_plugins.html) | implied volatility and the greeks | [Option-Greeks](option_greeks.html) |
| [roll](ibruby_plugins.html) | rolling an option or future to another strike or month | [Rolling](roll-options.html) |
| [spread-prototypes](ibruby_plugins.html) | straddles, strangles, calendars, verticals | [Spread Prototypes](spreads.html) |

### Accounts and Orders

| Plugin | What it adds | Documented in |
| ------ | ------------ | ------------- |
| [managed-accounts](ibruby_plugins.html) | `clients`, account and portfolio values | [Account Overview](account_overview.html) |
| [advanced-account](ibruby_plugins.html) | `preview`, `place`, `modify`, `close`, `cancel` per account | [Account-based Operations](account_based_operations.html) |
| [process-orders](ibruby_plugins.html) | keeps the order book of an account current | [Placing Orders (advanced)](order_workflow.html) |
| [order-prototypes](ibruby_plugins.html) | the order factories: limit, stop, trailing, adaptive | [Prototypes](order_prototypes.html) |
| [order-store](ibruby_plugins.html) | executed orders in a file per account | [Models and Persistence](database_overview.html) |
| [currency-close](ibruby_plugins.html) | swaps a currency balance into the base currency | [Plugins](ibruby_plugins.html) |

{% include tip.html content="Scripts which run unattended load the `connection-tools` plugin, whose `check_connection` detects and repairs the daily API restarts. See [Connect to the TWS](connect_to_tws.html#checking-a-connection)." %}

## Status

The components are used in production, and the [test suite](testing.html) covers them against a live Gateway. The gem requires Ruby 3.0 or newer and a TWS or Gateway whose API version is 201 or higher.

 (Last update: December 29, 2026)
{% comment %}
{% include links.html %}
{% endcomment %}
