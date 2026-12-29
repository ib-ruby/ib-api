---
title: IB-Ruby Console
tags: [troubleshooting, getting_started]
keywords: console, irb, playground, inspection
last_updated: December 27, 2026
summary: "A preconfigured IRB session for experimenting with the API."
sidebar: ibruby_sidebar
permalink: console.html
folder: ibruby
---

The gem ships an interactive console in its `bin/` directory. It connects on start-up, activates the usual set of plugins and leaves an IRB session open, with the connection bound to the constant `C`.

## Installing the Console in a Project

```
 $ cd {your project}
 $ ib_gem=`bundle info --path ib-api`
 $ cp -r $ib_gem/bin .
```

The console requires `ib-api` through Bundler, so run it from the project root:

```
 $ bundle exec ./bin/console
```

## Parameters

The first argument selects the target, the second one the client id. Without arguments it connects to the Gateway entry of `console.yml`.

```
 $ ./bin/console          # Gateway
 $ ./bin/console tws      # TWS
 $ ./bin/console g 2001   # Gateway, client id 2001
```

The ports and the default client id are read from `bin/console.yml`:

```yaml
:gateway:  "localhost:4002"
:tws:      "tws:7496"
:client_id: 2000
```

Change `tws:` to the machine the TWS runs on -- the shipped value refers to a host literally named `tws`. The ports have to match the API section of the TWS/Gateway configuration:

![Screenshot](images/tws-settings.png)

{% include note.html content="The console activates `connection-tools`, `symbols`, `market-price`, `order-prototypes`, `spread-prototypes`, `advanced-account` and `process-orders`, which in turn bring in `managed-accounts` and `verify`. It then connects, requests the account data and the open orders, so the session starts with the accounts of the logged-in user already filled." %}

## What It Prints

```
» IB-API Interactive Console <<
---------------------------------------------

Namespace is IB !

---------------------------------------------
F: Connected to server, version: 228, using client-id: 2000
---------------------------------------- OpenOrders -------------------------------------------
<Order: LMT GTC buy 1.0  @ 7.0 PreSubmitted #7/727847517 from 2000/DU4035275>
<Order: LMT GTC buy 100.0  @ 180.0 PreSubmitted #9/749082388 from 2000/DU4035278>

┌───────────────────┬───────────────────┬───────────────────┬───────────────────┐
│                                 Active Plugins                                │
├───────────────────┼───────────────────┼───────────────────┼───────────────────┤
│ advanced-account  │ connection-tools  │ managed-accounts  │ market-price      │
│ order-prototypes  │ process-orders    │ spread-prototypes │ symbols           │
│ verify            │                   │                   │                   │
└───────────────────┴───────────────────┴───────────────────┴───────────────────┘

----> C    points to the connection-instance
```

`C` is a live `IB::Connection`; every method documented under [IB-Connection](connection.html) is available on it.

```ruby
> puts C.clients.first.portfolio_values.to_human
> C.received[:Alert].last.to_human
  => "TWS Warning 2104: Market data farm connection is OK:usfarm"
```

## Array Expansion

The console monkey-patches `Array#method_missing`, so a message sent to an array is sent to each of its elements. That is only defined in the console, never in a script, and it turns a two-line `map` into a single call. `Object#inspect` is replaced by `to_human` where one exists, which is why the samples above print without calling `to_human` explicitly.

```ruby
> C.activate_plugin 'eod'
> bars = IB::Stock.new( symbol: 'GE' ).eod( duration: '10 D' )
> bars.class                  => Array
> bars.size                   => 10
> bars.first.class            => IB::Bar
> bars.first.attributes.keys
  => [:open, :high, :low, :close, :volume, :wap, :trades, :time, :created_at]
> bars.first.to_human
  => "<Bar: (10.07.24)00:00:00 wap 6.94 OHLC 6.89 7.02 6.85 6.94 trades 1243 vol 456789>"

> bars.close.to_f             # instead of bars.map { |b| b.close.to_f }
  => [6.89, 7.3, 7.32, 7.35, 7.31, 7.86, 7.66, 7.36, 7.13, 7.54]
```
