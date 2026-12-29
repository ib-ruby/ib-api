---
title: Connect to the TWS
tags: [connection]
keywords: connection, port, gateway, tws, client_id
last_updated: December 27, 2026
summary: "What has to be configured on the TWS/Gateway side before ib-api can connect."
sidebar: ibruby_sidebar
permalink: connect_to_tws.html
folder: ibruby
---

`ib-api` opens a socket to the API port of a running TWS or Gateway and speaks the Interactive Brokers protobuf protocol with it. Nothing has to be installed on top of the trading application itself.

```ruby
require 'ib-api'
ib = IB::Connection.new host: 'localhost:4002'
```

## Ports

There are two applications and two environments, so there are four ports:

| Application | Paper trading | Live |
| ----------- | ------------- | ---- |
| Gateway     | 4002          | 4001 |
| TWS         | 7497          | 7496 |

`IB::Connection.new` without arguments uses `127.0.0.1:4002`, which is why the examples in this documentation assume a locally running Gateway in paper-trading mode.

```ruby
IB::Connection.new host: '127.0.0.1:4001'   # live Gateway
IB::Connection.new host: 'localhost:7496'   # live TWS
IB::Connection.new port: 7497               # paper-trading TWS on localhost
```

{% include warning.html content="Connecting to a live port means orders go to a live account. Develop against a paper-trading port." %}

## Enabling the API

The API is disabled by default. In the trading application open **Configure &#8594; API &#8594; Settings** and make sure that:

* *Enable ActiveR and Socket* (TWS) / *Enable API connections* (Gateway) is checked,
* the *Socket port* matches the port you connect to,
* *Accept incoming socket connection on localhost only* is checked unless the script runs on another machine,
* the *Read-Only API* checkbox is off, if the script is supposed to place orders.

![Screenshot](images/tws-settings.png)

The Gateway additionally asks for an API client id in the login dialog when *Use read-only API* is off. Enter the same id the script uses, or let `ib-api` pick a random one.

## Client Id

Every connection is identified by a client id. Two connections with the same id are not accepted at the same time, so either let the gem choose one

```ruby
ib = IB::Connection.new          # client_id: rand(1001..9999)
```

or fix one per script, which makes orders traceable back to it:

```ruby
ib = IB::Connection.new client_id: 2000
```

A client id of `0` is special: the TWS then feeds the connection its own open orders as well, which is what the `process-orders` plugin relies on.

## Checking a Connection

`IB::Connection#connected?` only reports whether the socket is still open. A connection can be open while the route to the data center is gone, and the trading applications restart their API at least once a day. The **connection-tools** plugin adds a probe which answers that question:

```ruby
ib.activate_plugin :connection_tools

ib.check_connection       # => the CurrentTime message, or nil when the connection is dead
```

It sends a `:RequestCurrentTime` and waits `timeout:` (0.1 seconds) for the answer, making `max_tries:` (10) attempts. Every failed attempt reconnects, so a dead connection is detected after `timeout * max_tries` seconds at the latest. A reconnect drops all subscriptions, so they have to be placed *after* the check:

```ruby
ib.check_connection
ib.subscribe(:AccountUpdateTime) { |msg| ... }
```

The plugin also contributes `submit_to_alert_1102`, which watches the `1101`/`2102` alerts -- the trading application losing and restoring its own connection to IB -- and reconnects as soon as they arrive, and a retrying `try_connection` which waits 10 seconds between the first 50 attempts and 60 seconds afterwards. While the plugin is active, the plain connect step remains available as `connect_once`.

{% include warning.html content="`try_connection` and `check_connection` block until the connection works. In a script which must not stall, use [Connection#reconnect](connection.html#reconnecting) inside a `rescue IB::TransmissionError` block instead." %}
