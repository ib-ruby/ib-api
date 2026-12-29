---
title: Plugins
tags: [connection, getting_started]
keywords: plugins, activate_plugin, extensions
last_updated: December 29, 2026
summary: "The gem stays small; everything beyond sending and receiving messages is a plugin."
sidebar: ibruby_sidebar
permalink: ibruby_plugins.html
folder: ibruby
---

An `IB::Connection` without plugins only connects, exchanges messages and collects answers. Contract verification, market data, account data and order handling are contributed by plugins, which are plain Ruby files shipped with the gem.

## Activating a Plugin

```ruby
ib = IB::Connection.new
ib.activate_plugin :verify
ib.plugins          # => ["verify"]
```

A plugin name is the name of a file in the `plugins/ib/` directory of the gem, so `activate_plugin` replaces underscores with dashes before looking it up. Both spellings of the same plugin work; a name that has no corresponding file raises `IB::Error`:

```ruby
ib.activate_plugin :market_price     # loads plugins/ib/market-price.rb
ib.activate_plugin :process_order    # raises -- the file is process-orders.rb
```

Plugins may be passed to the constructor, listed in one call, or loaded lazily by the plugins that depend on them.

{% include note.html content="Several plugins do more than add methods: they subscribe to messages and fire workflow events while they load, and some activate other plugins. `advanced-account` activates `managed-accounts`; `process-orders` additionally calls `initialize_managed_accounts!` and `initialize_order_handling!`. Activate plugins before `try_connection!`, not after." %}

## Available Plugins

### Communication

| Plugin | Adds |
| ------ | ---- |
| `connection-tools` | `Connection#check_connection`, `#submit_to_alert_1102` and a retrying `try_connection`; the plain connect step stays available as `connect_once`. See [Connect to the TWS](connect_to_tws.html). |
| `alerts` | Dispatches incoming `Alert` messages to `IB::Alert.alert_<code>`, with `ignore_alert` and `log_alert_in_*` helpers. Activates `alerts/base-alert`, `alerts/gateway-alerts` and `alerts/order-alerts`. |

<div class="bs-callout bs-callout-note">
The <em>alerts</em> plugin does not subscribe for you; after activating it, feed the messages in yourself:

<pre>
ib.activate_plugin :alerts
ib.subscribe(:Alert) { |msg| IB::Alert.send( "alert_#{msg.code}", msg ) }
</pre>

The gateway- and order-alerts act on the plugins they depend on -- `connection-tools`, `managed-accounts` and `order-store` -- and must be activated after those.
</div>

### Contracts

| Plugin | Adds | Documented in |
| ------ | ---- | ------------- |
| `verify` | `Contract#verify` -- resolve a contract against the TWS. | [Verify](Verify_contracts.html) |
| `symbols` | Predefined contract collections and file-backed watchlists. Activates `verify`, `roll`, `spread-prototypes` and the `symbols/*` collections. | [Watchlists](watchlists.html) |
| `market-price` | `Contract#market_price`, with `delayed:`, `thread:` and `no_error:`. | [Market Price](market_price.html) |
| `eod` | `Contract#eod`, `get_bars`, `to_csv`, `from_csv` for historical bars. | [Historical Data](Historical_data.html) |
| `option-chain` | `option_chain`, `atm_options`, `itm_options`, `otm_options`. | [Option-Chains](atm_options.html) |
| `greeks` | `Option#request_greeks` and `Option#greek`. | [Option-Greeks](option_greeks.html) |
| `probability-of-expiring` | `Contract#probability_of_expiring` and `#probability_of_assignment` (Black-Scholes, `N(d2)`). | &ndash; |
| `roll` | `Option#roll` and `Future#roll`. | [Rolling](roll-options.html) |
| `spread-prototypes` | `Straddle`, `Strangle`, `Vertical`, `Calendar`, `StockSpread`. | [Spread Prototypes](spreads.html) |

### Accounts and Orders

| Plugin | Adds | Documented in |
| ------ | ---- | ------------- |
| `managed-accounts` | `clients`, `advisor`, `get_account_data`, account and portfolio values on `IB::Account`. | [Account Overview](account_overview.html) |
| `advanced-account` | `Account#add` (aliases `place`, `place_order`) with `margin:`, `#preview`, `#modify`, `#close`, `#cancel`, `#locate_order`, `#account_data_scan`. Activates `managed-accounts`. | [Account-based operations](account_based_operations.html) |
| `process-orders` | `initialize_order_handling`, `request_open_orders`, `request_completed_orders`; keeps `Account#orders` in step with the TWS. | [Order workflow](order_workflow.html) |
| `order-prototypes` | The `<Prototype>.order` factories: `Limit`, `SimpleStop`, `TrailingStop`, `Adaptive`, `MarketIfTouched` and the rest. | [Prototypes](order_prototypes.html) |
| `order-store` | Writes executed orders to a file per account, `clients/{account-id}.orders`; the directory is configurable through `IB::OrderStore.base_dir`. Needs `process-orders`. | &ndash; |
| `currency-close` | `Account#base_currency`, `#currency_balance`, `#currency_close_order`, `#close_currency`. Needs `advanced-account`. | &ndash; |
| `auto-adjust` | `Order#auto_adjust`, which rounds `limit_price` and `aux_price` to the `min_tick` of the contract. Reads the contract details, so `verify` has to be activated as well. | [Order workflow](order_workflow.html) |

`Account#add` adjusts the prices itself only when `auto-adjust` is active; without the plugin, or with `auto_adjust: false`, the prices go out unchanged. When the TWS answers with alert `110` (*the price does not conform to the minimum price variation*), `add` adjusts and resends the order, unless `auto_adjust:` is false.

## Optional Dependencies

`probability-of-expiring` requires the `distribution` gem for the normal distribution function. That gem is not a dependency of `ib-api`; add it to your `Gemfile` if you want the calculation.

```ruby
gem 'distribution'
```
