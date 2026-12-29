---
title: Placing Orders (advanced)
tags: [orders]
keywords: orders, order handling, preview, place, modify, cancel, margin
last_updated: December 29, 2026
summary: "The order life cycle on an account: preview, place, modify, cancel."
sidebar: ibruby_sidebar
permalink: order_workflow.html
folder: order
---
<div class="bs-callout bs-callout-info">
To use the features described, activate the <em>process-orders</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :process_orders
</pre>
</div>

Loading `process-orders` activates `managed-accounts`, calls `initialize_managed_accounts!` and `initialize_order_handling!`, and thereby walks the connection to the `account_based_orderflow` state. It then keeps `Account#orders` in step with the TWS by following `OpenOrder`, `OrderStatus`, `ExecutionData` and `CommissionReport`, so an order object is updated by the answers it provokes rather than by the script that placed it.

## Setup

```ruby
ib = IB::Connection.new
ib.activate_plugin :process_orders, :order_prototypes, :symbols
u =  ib.clients.first
c =  IB::Symbols::Stocks.msft        # Microsoft
o =  IB::Limit.order size: 100, price: 500
```

`order-prototypes` provides the `Limit.order` factory. Prices have to honour the minimum price variation of the contract; that rounding is the work of `Order#auto_adjust`, which the [auto-adjust](ibruby_plugins.html) plugin contributes and which `Account#add` applies unless it is switched off with `auto_adjust: false`. Without the plugin the prices go out unchanged.

## Preview

`Account#preview` sends the order as a what-if order and returns the answered record -- see [Preview and Margin Impact](order_preview.html).

```ruby
> z = u.preview order: o, contract: c
  => <Order: LMT GTC buy 100.0  @ 500.0 PreSubmitted #/1699720638 from 2000/DU4035275 fee: 0.8>
> z.order_state.forecast
  => {:init_margin=>0.5916e5,
      :maint_margin=>0.503e5,
      :equity_with_loan=>0.7e6,
      :commission=>nil,
      :commission_currency=>"USD",
      :warning=>""}
```

`forecast` summarises the `*_after` values of the `OrderState` which answered the what-if order; the misspelled `forcast` is still an alias of it.

## Place

```ruby
> u.add order: o, contract: c
  => 40
```

`add` -- `place` and `place_order` are aliases of it -- takes the next free `local_id` from the connection, stamps `placed_at` and transmits the order. The object passed in is the one that is tracked from then on:

```ruby
> o.to_human
  => "<Order: LMT GTC buy 100.0  @ 500.0 Submitted #40/1699720638 from 2000/DU4035275>"
```

The same call can guard itself against the margin impact. `margin:` sends the what-if first and refuses the transmission when the forecast leaves less of the equity free than requested:

```ruby
u.add order: o, contract: c                 # transmit
u.add order: o, contract: c, margin: 0.25   # only if 25 % of the equity stays free
```

The measure is `init_margin / equity_with_loan` of the forecast; when the buffer is not left, an `IB::SymbolError` is raised and nothing goes out. An account which reports no equity gets a log line instead of a verdict, and the order is transmitted -- see [Preview and Margin Impact](order_preview.html#margin-as-a-condition-of-placing).

{% include warning.html content="An order object may travel through the whole life cycle, but it may not be transmitted twice: `Connection#place_order` refuses with `local_id present. Order is already placed, use modify_order instead` as soon as the object carries a `local_id`. Use `modify` for an order which is out at the broker. A direct call to `preview` also leaves traces on the object -- `what_if` set, contract taken off, `local_id` consumed -- so work with the order it returns; the `margin:` check inside `add` and `close` undoes them before transmitting." %}

## Modify

Change the order object and let the account send the correction:

```ruby
> o.limit_price = 350
> u.modify order: o
> o.to_human
  => "<Order: LMT GTC buy 100.0  @ 350.0 Submitted #40/1699720638 from 2000/DU4035275>"
```

`Account#modify` waits one second for the `OpenOrder` echo with the same `local_id`; when none arrives it raises `IB::TransmissionError` with `order ... is not accepted`. `Account#modify_order` is the same method and additionally accepts `local_id:`, `order_ref:` or `contract:` to identify the order, in which case it looks the order up in `Account#orders` first.

## Cancel

```ruby
> u.cancel order: o
> u.orders.to_human
  => ["<Order: LMT GTC buy 100.0  @ 350.0 Cancelled #40/1699720638 from 2000/DU4035275>"]
```

`Account#cancel` is a thin wrapper over `Connection#cancel_order order.local_id`, which also accepts a plain local id and any number of them at once.

## Closing and Reversing

`Account#close` sizes the order from the position rather than from the order: it reads `portfolio_values`, so account data must be loaded, and sends a new order of the opposite sign.

```ruby
u.close order: o                  # close the whole position
o.total_quantity = 0.5            # a quantity below 1 is read as a share of the position
u.close order: o                  # close half of it
u.close order: o, reverse: true   # twice the position, ie. open the opposite one
```

`close` overwrites `total_quantity` and `action` and clears `local_id`, because what it sends is a new order. When the portfolio holds nothing of that contract it logs `Cannot close ... - no position detected` and sends nothing.

## Orders Which Left The Book

Executed and cancelled orders drop out of the open-orders feed and with it out of `Account#orders`. The `process-orders` plugin asks the server for them:

```ruby
> ib.request_completed_orders
  => ["<Order: LMT GTC sell 100.0  @ 350.0 Filled #41/1699720711 from 2000/DU4035275>"]

> ib.request_completed_orders api_only: true        # just the ones of this client id
  => []
```

The method subscribes to `CompletedOrder` and `CompletedOrdersEnd`, sends the request and waits for the end marker -- `timeout:` 10 seconds, then `IB::TransmissionError`. What it returns are freshly built `IB::Order` instances with their contracts and their final `OrderState`. They are deliberately not added to `Account#orders`: they are no longer actionable, and `locate_order` searches that list, so it will not find them.

The messages themselves can be watched as well. `CompletedOrder` answers `order`, `contract` and `order_state` like an `OpenOrder` does -- including `local_id`, `perm_id`, `client_id` and `status` -- and its state carries two extras, `completed_status` (the TWS description, e.g. `Filled Size: 1`) and `completed_time`. `CompletedOrdersEnd` closes the list.

The request is id 99 and needs server version 204. It has no constant in `IB::Messages::Outgoing`, so sending it by hand takes the snake_case name: `ib.send_message :request_completed_orders, api_only: false`.

## One Order Object Per Account

The order object accumulates its `OrderState` records, which is what makes `locate_order` and the margin checks work. It is fine -- and intended -- to reuse one object through `preview`, `place` and `modify`. Never use the same object for two accounts or two contracts: the state records and the `local_id` are shared by the object, so the second account would be updated with the answers of the first.
