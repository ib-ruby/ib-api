---
title: IB-Connection
tags: [connection]
keywords: connection, connection handling, workflow, states
last_updated: December 26, 2026
summary: "IB::Connection is the single point of contact with the TWS or Gateway."
sidebar: ibruby_sidebar
permalink: connection.html
folder: ibruby
---

`ib-api` provides `IB::Connection.new` to talk to the TWS or to the Gateway.

```ruby
ib = IB::Connection.new host: '127.0.0.1:4002'  # IB Gateway (paper trading); 4001 is the live one
                         # or  'localhost:7497'  # TWS       (paper trading); 7496 is the live one
```

Called without arguments it connects to a locally running Gateway in paper-trading mode on port 4002.

{% include note.html content="The most recently created instance is always available as `IB::Connection.current`." %}

### Options

| Option        | Default                | Description |
| ------------- | ---------------------- | ----------- |
| `host:`       | `'127.0.0.1:4002'`     | `host:port`. A `port:` argument overrides the port given here. |
| `client_id:`  | `rand(1001..9999)`     | The API client id. The TWS/Gateway rejects a second connection that reuses an id already in use. |
| `received:`   | `false`                | Store every incoming message in the `received` hash. |
| `plugins:`    | `[]`                   | Plugins to activate immediately. |
| `logger:`     | `nil`                  | A `Logger` object to use instead of the built-in one. |

Unrecognised keywords are ignored, so `IB::Connection.new( port: 7496 )` connects to `127.0.0.1:7496`.

A block is yielded the new instance, which is a convenient way to activate plugins before connecting:

```ruby
ib = IB::Connection.new(host: 'localhost:7497') { |c| c.activate_plugin :verify }
```

## Operating States

Connections are governed by a small `workflow` state machine.

| State                      | | Event | | State |
| -------------------------- | - | ----- | - | ----- |
| `virgin`                   | &#8594; | `try_connection`            | &#8594; | `ready` |
|                            | &#8594; | `activate_managed_accounts` | &#8594; | `gateway_mode` |
|                            | &#8594; | `collect_data`              | &#8594; | `lean_mode` |
| `lean_mode`                | &#8594; | `try_connection`            | &#8594; | `ready` |
| `gateway_mode`             | &#8594; | `try_connection`            | &#8594; | `ready` |
|                            | &#8594; | `initialize_managed_accounts` | &#8594; | `account_based_operations` |
| `ready`                    | &#8594; | `initialize_managed_accounts` | &#8594; | `account_based_operations` |
|                            | &#8594; | `disconnect`                | &#8594; | `disconnected` |
| `account_based_operations` | &#8594; | `initialize_order_handling` | &#8594; | `account_based_orderflow` |
|                            | &#8594; | `disconnect`                | &#8594; | `disconnected` |
| `account_based_orderflow`  | &#8594; | `disconnect`                | &#8594; | `disconnected` |
| `disconnected`             | &#8594; | `try_connection`            | &#8594; | `ready` |
|                            | &#8594; | `activate_managed_accounts` | &#8594; | `gateway_mode` |

Events are fired by appending `!` to the event name. Calling an event that the current state does not allow raises `Workflow::NoTransitionAllowed`.

```ruby
ib = IB::Connection.new
ib.workflow_state     # => "virgin"
ib.try_connection!
ib.workflow_state     # => "ready"
ib.disconnect!
ib.workflow_state     # => "disconnected"
```

## What Happens On Connect

`try_connection!` opens a TCP socket to `host:port`, performs the API handshake and starts a reader thread.

The client offers the protocol range it implements -- `v100..228` -- and the server answers with its own API version and its connect time. Every message is then exchanged as a protobuf frame: a four-byte big-endian length, a four-byte message id and the encoded message body. Message ids above 200 are protobuf messages.

```ruby
ib = IB::Connection.new
ib.try_connection!
ib.server_version     # => 228
ib.connected?         # => true
ib.next_local_id      # => 12      (received with the NextValidId message)
```

{% include note.html content="A server version of at least 201 is required. The individual message groups were introduced over several server versions, so a too-old server rejects the message rather than silently ignoring it. See [Server Versions](#server-versions)." %}

When the connection drops, the reader thread stops. Sending to a closed connection raises `IB::TransmissionError` or `Errno::EPIPE`; a broken pipe is caught and triggers a reconnect.

## Sending Messages

`send_message` is the low-level interface to the server.

```ruby
ib.send_message message_name, arguments_hash
```

`message_name` may be the symbol of an outgoing message, its class, or an instance of it. The argument names are snake-case Ruby; `lib/ib/protobuf/requests.rb` maps them onto the fields of the corresponding protobuf request.

```ruby
> contract = IB::Stock.new symbol: 'TAP'
> ib.send_message :RequestContractData, contract: contract
  => 14                    # the request id the message was sent with
```

The return value is the `reqId` or `orderId` the message carries, or `true` for messages that carry neither. See [Request-ID](message_request_id.html).

`send_message` raises `IB::Error` when the connection is down and `IB::TransmissionError` when the server version does not support the message or the message has no protobuf serializer. The set of sendable messages is documented in [List of Messages](message_correct_arguments.html).

## Receiving Messages

Incoming messages can be collected in the `received` hash, keyed by message type:

```ruby
ib = IB::Connection.new
ib.received = true         # must be set before connecting to keep the initial messages
ib.try_connection!
puts ib.received.values.to_human
  => ["<NextValidId: local_id 12 >"],
     ["TWS Warning 2104: Market data farm connection is OK:hfarm",
      "TWS Warning 2106: HMDS data farm connection is OK:ushmds",
      "TWS Warning 2158: Sec-def data farm connection is OK:secdefil"],
     ["<ManagedAccounts: DF167347 - DU167348 - DU167349>"]
```

`received?`, `clear_received` and the plain hash access cover the rest:

```ruby
ib.received?(:OpenOrder, 2)    # => false      (are there at least two OpenOrder messages?)
ib.clear_received(:Alert)      # drop one type; without arguments it clears all of them
```

Alternatively, subscribe to message types and handle them as they arrive. `subscribe` accepts message symbols, message classes and a `Regexp` matching class names, and returns a subscription id for `unsubscribe`.

```ruby
id = ib.subscribe(:Alert, :AccountValue) { |msg| puts msg.to_human }
ib.unsubscribe id
```

`wait_for` blocks until a condition is met and returns `true` or `false`. Its first argument may be a timeout in seconds; the default is one second.

```ruby
ib.wait_for :ContractDataEnd           # up to one second
ib.wait_for 5, :OpenOrder              # up to five seconds
ib.wait_for { ib.received?(:AccountDownloadEnd) }
```

## Server Versions

Messages were moved to protobuf in groups. `IB::Protobuf::ServerVersions::MINIMUMS` maps each message to the server version that introduced it; the important ones are:

| From version | Message group |
| ------------ | ------------- |
| 201 | protobuf transport, executions |
| 203 | orders: `PlaceOrder`, `CancelOrder`, `RequestGlobalCancel` |
| 204 | `RequestOpenOrders`, `RequestAllOpenOrders`, `RequestCompletedOrders` |
| 205 | `RequestContractData` |
| 206 | market data: `RequestMarketData`, `RequestMarketDepth` |
| 207 | accounts: `RequestAccountData`, `RequestPositions`, `RequestAccountSummary`, `RequestManagedAccounts` |
| 208 | historical and tick data: `RequestHistoricalData`, `RequestRealTimeBars`, `RequestTickByTickData` |
| 209 | news and WallStreetHorizon |
| 210 | scanners and P&L |
| 211 &ndash; 213 | options calculations, market data alternatives, `RequestIds`, `StartApi`, display groups |
| 215 | `CancelContractData`, `CancelHistoricalTicks` |
| 219 / 221 | `RequestConfig` / `UpdateConfig` |

## Placing Orders

Three helpers wrap the `PlaceOrder` and `CancelOrder` messages:

```ruby
ib.place_order  order, contract      # assigns client_id and local_id, then sends
ib.modify_order order, contract      # same, but keeps the existing local_id
ib.cancel_order order.local_id       # accepts any number of local_ids
```

`place_order` refuses an order that already carries a `local_id` -- use `modify_order` for an order that is out there. `next_local_id` is incremented automatically; it is fetched from the server on demand if it is not known yet.

{% include note.html content="With the [advanced-account](ibruby_plugins.html) plugin loaded, `Account#place_order` and its alias `Account#place` take keyword arguments -- `place_order order:, contract:` -- and add margin checks and auto-adjustment. The `Connection` methods above stay positional and remain available on `IB::Connection`." %}

```ruby
ib = IB::Connection.new( host: 'localhost:7497', received: true )
ib.activate_plugin :order_prototypes
ib.try_connection!

contract  = IB::Stock.new symbol: 'WFC'
buy_order = IB::Limit.order size: 100, price: 21, account: 'U123456'

ib.place_order buy_order, contract
ib.wait_for :OrderStatus
puts ib.received[:OrderStatus].to_human
  => ["<OrderState: Submitted #17/1528367295 from 2000 filled 0.0/100.0 at 0.0/0.0 >"]
```

## Reconnecting

`reconnect` restores the operating state after a disconnect: individual subscriptions are dropped, the connection is re-established and the workflow is walked back to where it was.

```ruby
ib.reconnect
```

Because a lost connection surfaces as `IB::TransmissionError`, the intended pattern is:

```ruby
account = ib.clients.first
before  = account.orders
begin
  account.place order: IB::Limit.order( size: 100, price: 10 ),
                contract: IB::Stock.new( symbol: 'F' )
rescue IB::TransmissionError
  ib.reconnect
  retry if before == account.orders   # the order never left this machine
end
```

{% include warning.html content="Subscriptions placed before the reconnect are gone. Re-subscribe after reconnecting." %}

## Errors

| Class | Raised when |
| ----- | ----------- |
| `IB::Error` | the connection is not usable |
| `IB::ConnectionError` | a message is sent to a client that never connected |
| `IB::TransmissionError` | the server rejects a message, or a transmission breaks down |
| `IB::ArgumentError` | an argument is missing or malformed |
| `IB::VerifyError` | a contract could not be verified |
| `IB::LoadError` | no contract matches the request |
