# ib-api

Ruby interface to the Interactive Brokers API — TWS and IB Gateway.

> ## Version 1054.1 — the protobuf interface
>
> `ib-api` now exchanges **protobuf** messages with the IB server. The dash-separated
> text protocol and its buffer-parsing are gone. Everything above the socket — models,
> subscriptions, plugins — kept its shape; what changed is how a request is serialized
> and how an answer is decoded.
>
> The gem is published: `gem install ib-api`. Its documentation lives in
> [`docs/`](docs/index.md) and is rendered at
> [ib-ruby.github.io/ib-api](https://ib-ruby.github.io/ib-api/).

---

## Changelog

### 1054.1 — 2026-12-27

**Transport**

* One TCP connection, one frame format: `uint32 length | uint32 message_id | protobuf
  payload`. A protobuf frame carries `message_id + 200`, which is how the reader
  recognises it.
* 200 generated message classes ship in `lib/ib/protobuf/messages`; the id tables are in
  `lib/ib/protobuf/message_ids.rb`.
* The handshake offers the client version range `v100..228`. Protobuf starts at server
  version **201**; below it the text protocol would be needed and is not implemented
  anymore, so such a server is rejected at the handshake instead of being misread.
* Outgoing: models → protobuf (`IB::Protobuf::Requests`, `IB::Protobuf::Models`).
  Incoming: protobuf → the known `IB::Messages::Incoming` classes
  (`IB::Protobuf::MessageAdapter`). `subscribe`, `wait_for`, `received` and `to_human`
  behave exactly as before.
* 57 outgoing requests are wired end-to-end. An id which has no request builder yet
  raises `IB::TransmissionError` and can still be sent through
  `IB::Protobuf::Client#send` — see [Going raw](#going-raw).

**Public API**

* `IB::Connection#place_order`, `#modify_order`, `#cancel_order` are the only
  transmission primitives. The `order-flow` plugin is deleted, and with it
  `order.place` / `order.modify`, which duplicated `Connection` and had gone stale.
* The received-buffer is opt-in: `IB::Connection.new received: true`, or
  `ib.received = true`. Without it only subscriptions see the messages.
* Account-centric trading lives in `advanced-account`: `add` (aliases `place`,
  `place_order`), `close`, `preview`, `modify_order`, `cancel`, `locate_order`. The
  margin gate is now a parameter — `add order: o, margin: 0.05` — and
  `Order#check_margin` is replaced by `preview(...).order_state.forecast`.
* `alerts` is a single plugin which pulls in
  `plugins/ib/alerts/{base,gateway,order}-alerts.rb`.
* Orders which were taken from a TWS answer carry `transmit == false`. Set
  `order.transmit = true` before re-transmitting a stored record, otherwise TWS applies
  the change locally and stays silent.
* `ScannerData` carries a whole result set; its end is announced by an own
  `ScannerDataEnd` message.
* Orders which left the book are retrievable: `ib.request_completed_orders`
  (`api_only:`, `timeout:`) returns them as `IB::Order`s with their contracts and final
  order states. The `CompletedOrder` message answers `order`, `contract` and `order_state`
  as an `OpenOrder` does and adds `completed_status` and `completed_time`;
  `CompletedOrdersEnd` closes the list.
* Version 1054.1 — the version number names the IB API release whose protobuf
  definitions are shipped.

The full history is in [changelog.md](changelog.md).

---

## Capabilities

### On the wire

| | |
|---|---|
| Protocol | protobuf frames over a single TCP socket |
| Server versions | 201 – 228 (verified live against 228) |
| Client version range | `v100..228` |
| Message classes | 200 generated `.proto` classes |
| Outgoing message ids | 85 known, 57 with request serializers |
| Incoming message ids | 81 decoded and adapted into `IB::Messages::Incoming` |
| Runtime | a reader thread, thread-safe send/subscribe, no manual polling |

Feature groups become protobuf-capable in steps. `IB::Protobuf::ServerVersions` is the
single source of truth; sending something newer than the connected server raises
`IB::TransmissionError` and names the required version.

| Since server version | protobuf for |
|---|---|
| 201 | executions |
| 203 | place / cancel order, global cancel |
| 204 | open orders, all open orders, auto open orders, completed orders |
| 205 | contract data (verification) |
| 206 | market data, market depth, market data type |
| 207 | account data, managed accounts, positions, account summaries (single and multi) |
| 208 | historical data, real-time bars, head timestamp, histogram, historical ticks, tick-by-tick |
| 209 | news bulletins, articles, providers, historical news, WSH |
| 210 | scanner subscriptions, PnL, PnL-single |
| 211 | FA, option exercise, implied-volatility / option-price calculation |
| 212 | sec-def opt params, soft dollar tiers, family codes, matching symbols, smart components, market rules, user info |
| 213 | id requests, current time, `start_api`, server log level, verification, display groups, market depth exchanges |
| 215 | cancel contract data, cancel historical ticks |
| 219 / 221 | config request / config update |

The table describes the protocol, not the wrapper. 57 of the 85 outgoing ids have a
request builder today; the remaining ones — `request_pnl(_single)`,
`request_historical_ticks`, `request_tick_by_tick_data`,
`request_matching_symbols`, `request_smart_components`, `request_soft_dollar_tiers`,
`request_market_rule`, `request_user_info`, `request_current_time_in_millis`,
`request_wsh_meta_data`, `request_wsh_event_data`, their cancel counterparts,
`request_config`/`update_config` and the verify/display-group requests — are answered
when the server sends them, but have to be submitted through the client directly, see
[Going raw](#going-raw). The retired Reuters fundamental-data requests have no protobuf
messages at all.

### What the gem does for you

* **Contracts** — `IB::Stock`, `IB::Option`, `IB::Future`, `IB::Index`, `IB::Forex`,
  `IB::Bag`, `IB::Spread`, plus the plain `IB::Contract` for every other `sec_type`.
  Verified against the server (`contract.verify`) and cached with their `con_id`,
  multiplier, min-tick and trading class.
* **Market data** — snapshots, generic and string ticks, market depth, real-time bars,
  historical bars (`contract.eod`, `:RequestHistoricalData`), histogram, head timestamp,
  `contract.market_price`.
* **Orders** — placement, modification, cancellation, what-if previews, commissions,
  order states and alerts; conditional orders (price, time, margin, volume), combo legs
  for `IB::Bag`, parent/child (attached) orders, and prototypes which validate their own
  parameters (`IB::Limit.order`, `IB::Market.order`, `IB::Stop.order`, …).
* **Accounts** — managed accounts behind one connection, account and portfolio values,
  positions (single and multi), account summaries, currency balances and currency
  closing.
* **Automation** — 18 plugins which extend `Connection`, `Account`, `Contract` and
  `Order` — see [Plugins](#plugins).
* **No code generation at runtime** — the `.proto`-derived classes are shipped; the only
  heavyweight dependency is `google-protobuf`.

---

## Requirements

* Ruby >= 4.0
* TWS or IB Gateway with an API server version >= 201, and *"Enable ActiveX and Socket
  Clients"* switched on in its API configuration
* `google-protobuf`, `activemodel`/`activesupport`, `zeitwerk`, `workflow`, `ox`,
  `rexml`, `terminal-table` — installed as gem dependencies

## Installation

```
$ gem install ib-api
```

Or in a `Gemfile`:

```ruby
gem 'ib-api'
```

From a checkout:

```
$ bundle install
$ bundle exec rake install
```

---

## Quick start

```ruby
require 'ib-api'

ib = IB::Connection.new host: '127.0.0.1', port: 4002, received: true
ib.try_connection!
# => F: Connected to server, version: 228, using client-id: 4312

ib.wait_for :ManagedAccounts, 5
# => true
ib.received[:ManagedAccounts].first.accounts_list
# => "DF4035274,DU4035275,DU4035276,DU4035277,DU4035278,DU4035279"
```

`received: true` collects every answer in `ib.received` — handy in a console and in
tests. In production code subscribe instead, and leave the buffer off.

A contract, verified and priced:

```ruby
ib.activate_plugin :verify, :market_price

ge = IB::Stock.new symbol: 'GE'
ge.verify.first.attributes
# => {con_id: 498843743, symbol: "GE", sec_type: "STK", exchange: "SMART",
#     primary_exchange: "NYSE", currency: "USD", trading_class: "GE", ...}

ge.market_price
# => 0.36012e3
```

An account:

```ruby
ib.activate_plugin 'managed-accounts'
ib.initialize_managed_accounts!      # connects and enumerates the linked accounts
ib.get_account_data                  # fills account_values and portfolio_values

account = ib.clients.first
account.account
# => "DU4035275"
account.portfolio_values.size
# => 12
account.account_values.size
# => 143
puts account.portfolio_values.as_table
```

---

## Sending and receiving

Everything goes through the connection:

```ruby
ib.send_message :RequestMarketData, contract: ge, snapshot: true
ib.send_message :RequestAccountData, subscribe: true, account_code: 'DU4035275'
ib.send_message :RequestCurrentTime
```

`send_message` accepts the message name (`:PlaceOrder`), its class
(`IB::Messages::Outgoing::PlaceOrder`) or an instance, and translates the
`snake_case` keyword arguments into protobuf fields. It returns the request/order id it
used, and raises `IB::TransmissionError` if the connected server does not speak protobuf
for that request.

Answers reach you in one of two ways:

```ruby
# 1) push: a subscriber per message type
id = ib.subscribe(:OrderStatus) { |msg| puts msg.to_human }
ib.unsubscribe id

# 2) pull: wait for the message to show up in the buffer
ib.wait_for :OpenOrder, 5
ib.received[:OpenOrder].map(&:to_human)
```

`wait_for` also takes a block (`ib.wait_for { received?(:TickSnapshotEnd) }`) and
several conditions at once. If the reader thread is not running — for instance in a test
without a live socket — `wait_for` pumps the socket itself.

The workflow state machine decides what a connection may do:
`virgin` → `ready` / `gateway_mode` / `lean_mode` → `account_based_operations` →
`account_based_orderflow`, with `reconnect` restoring the state after the daily TWS
reset (`ib.activate_plugin :connection_tools` and then `ib.check_connection`).

---

## Data requests

```ruby
ib.send_message :RequestHistoricalData,
                contract: ge, bar_size: '1 day', duration: '3 M',
                what_to_show: 'TRADES', use_rth: true, end_date_time: '', request_id: 777

ib.wait_for :HistoricalData, 5
# => true
bars = ib.received[:HistoricalData].first.results
bars.first.attributes
# => {time: Mon, 28 Sep 2026, open: 0.32146e3, high: 0.32301e3, low: 0.31524e3,
#     close: 0.31824e3, volume: 2348866, wap: ..., trades: ...}
```

Or let the `eod` plugin do the bookkeeping:

```ruby
ib.activate_plugin :eod
puts ge.eod(duration: '3M').first.to_human
# polars: true returns a DataFrame instead of an Array of IB::Bar
```

---

## Orders

On a plain connection:

```ruby
ib.activate_plugin :order_prototypes

stock = IB::Stock.new symbol: 'TAP'
order = IB::Limit.order action: :buy, size: 100, price: 35

ib.place_order order, stock     # => local_id
ib.wait_for :OrderStatus
ib.received[:OrderStatus].map(&:to_human)
# => ["<OrderState: Submitted #17/1528367295 from 2000 filled 0.0/100.0 at 0.0/0.0 >"]

ib.modify_order order, stock    # change a field first: order.limit_price = 34.5
ib.cancel_order order.local_id
```

On an account — this verifies the contract, auto-adjusts the price to the min-tick,
keeps the bookkeeping and can refuse the trade on a margin budget:

```ruby
ib.activate_plugin :verify, 'managed-accounts', 'process-orders', 'advanced-account'
ib.initialize_managed_accounts!
ib.get_account_data

account = ib.clients.first
f36     = IB::Stock.new symbol: 'J36', exchange: 'SGX'
order   = IB::Limit.order action: :buy, size: 100, price: 65.5

account.preview contract: f36, order: order
# => {init_margin: ..., maint_margin: ..., equity_with_loan: ...,
#     commission: 5.24, commission_currency: "USD", warning: ""}

account.add order: order, contract: f36, margin: 0.05   # => local_id
account.locate_order local_id: order.local_id           # => the order record
account.modify_order order: order                       # after changing a price
account.close    order: order                           # flip the position
account.cancel   order: order
```

`margin: 0.05` previews first and raises `IB::SymbolError` if the trade would consume
more than 5 % of the account's equity — a gate, not a request.

---

## Plugins

Plugins are plain files in `plugins/ib/` which reopen `IB::Connection` (or a model).
Underscores and dashes are interchangeable in the name.

```ruby
ib.activate_plugin :verify, :market_price, 'managed-accounts'
```

| Plugin | Provides |
|---|---|
| `connection-tools` | `check_connection`, `try_connection` with retry, `submit_to_alert_1102` |
| `verify` | `contract.verify` — the server's answer instead of a guess |
| `symbols` | predefined contracts and watchlists: `IB::Symbols::Forex.eur_aud`, `IB::Symbols::Stocks.<key>` backed by `symbols/*.yml` |
| `market-price` | `contract.market_price`, raw ticks in `contract.misc` / `_bars` |
| `managed-accounts` | `clients`, `get_account_data`, `portfolio_values`, `account_values` |
| `advanced-account` | `add`/`close`/`preview`/`modify_order`/`cancel`/`locate_order` on an account |
| `process-orders` | order bookkeeping per account, `request_open_orders` |
| `order-store` | persists executed orders per account to `clients/{account}.orders` |
| `auto-adjust` | `order.auto_adjust` to the next valid min-tick |
| `currency-close` | `account.close_currency('AUD')` — swaps a currency balance into the base currency |
| `order-prototypes` | `IB::Limit.order`, `IB::Market.order`, `IB::Stop.order`, `IB::Discretionary.order`, … |
| `spread-prototypes` | vertical, straddle, strangle, calendar, butterfly, stock spreads as `IB::Bag` |
| `option-chain` | `contract.option_chain right: :call` |
| `greeks` | `option.request_greeks`, `option.greeks` |
| `probability-of-expiring` | `option.probability_of_expiring` |
| `eod` | `contract.eod`, `contract.get_bars`, `to_csv` / `from_csv` |
| `roll` | `future.roll to: '3m'` — the spread and both legs of a roll |
| `alerts` | dispatches `IB::Alert.alert_<code>` for gateway and order alerts |

---

## Going raw

The protobuf layer is usable on its own, without the connection wrapper — useful for a
request which has no serializer yet:

```ruby
client = IB::Protobuf::Client.new host: '127.0.0.1', port: 4002, client_id: 7
client.subscribe(:account_value) { |msg| puts "#{msg.accountName}: #{msg.key} = #{msg.value}" }
client.send :request_account_data,
            Protobuf::AccountDataRequest.new(subscribe: true, acctCode: 'DU4035275')
deadline = Time.now + 5
client.poll timeout: 0.2 while Time.now < deadline
# => DU4035275: AccountType = INDIVIDUAL
# => DU4035275: AccountCode = DU4035275
```

Note the field names: at this level it is IB's `acctCode` / `accountName`, not ib-api's
`account_code`. `poll` is the read step — the client has no reader thread of its own.
`IB::Protobuf::Frame`, `StreamParser`, `Encoder`, `Decoder` and `MessageAdapter` are the
parts the connection itself uses, and are public for the same reason.

---

## Console

```
$ bin/console g      # Gateway, target from bin/console.yml
$ bin/console t      # TWS
```

`C` is the connection; `C.received`, `C.clients`, `C.plugins` are the usual entry points.

## Tests

Edit `spec/spec.yml` first — `:account` has to be one of your own account ids, even when
you connect to a single account, and `:market_data: true` enables the examples which need
a market-data subscription.

```
$ bundle exec rake spec        # everything
$ bundle exec guard            # continuous
$ bundle exec rspec spec/ib/connect_spec.rb
```

These are **live integration specs**: they connect to the Gateway/TWS of `spec.yml` and
the examples in `spec/ib/orders` place and cancel orders, so run them against a paper
account. To keep orders out of a run:

```
$ bundle exec rspec --exclude-pattern 'spec/ib/orders/**/*_spec.rb'
```

Each spec file which establishes its own connection needs a process of its own — a
second `establish_connection` inside one rspec run makes `require` return false and every
example of that file dies on `Could not load Plugin 'verify'`:

```
$ for f in spec/ib/plugins/*_spec.rb; do bundle exec rspec "$f"; done
```

## Contributing

Bug reports and pull requests are welcome. This project is intended to be a safe,
welcoming space for collaboration, and contributors are expected to adhere to the
[Contributor Covenant](http://contributor-covenant.org) code of conduct.

Everyone interacting in this project's codebases, issue trackers, chat rooms and mailing
lists is expected to follow the [code of conduct](CODE_OF_CONDUCT.md).

## License

MIT — see [LICENSE](LICENSE).
