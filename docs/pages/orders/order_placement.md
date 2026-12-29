---
title: Placing Orders (plain vanilla)
tags: [orders]
keywords: orders, messages
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: order_placement.html
folder: order
---

## Place by sending a Message

To place an order, a `:PlaceOrder`-message has to be transmitted. It takes the contract, the order and the `local_id` under which the order is registered at the server:

```ruby
ib =  IB::Connection.new
ib.activate_plugin :order_prototypes, :symbols
ib.try_connection!
ib.send_message :PlaceOrder,
                contract: IB::Symbols::Stocks.wfc,
                order: Limit.order(size: 100, price: 22, account: 'DU4035279'),
                local_id: ib.next_local_id
 => 41
```

The server answers with an `:OpenOrder` and an `:OrderStatus`-message. `send_message` returns the transmitted `orderId`.

The same message modifies an order: transmitting a `:PlaceOrder`-message with an unchanged `:local_id` replaces the order at the server, without any warning. A new order therefore needs a new id. `Connection#next_local_id` is initialised by the `:NextValidId`-message which arrives with the connection, and `place_order` increments it, so there is no need to count order-ids by hand.

## Place with IB::Connection-methods

To avoid unintended order-modifications, `place_order`, `modify_order` and `cancel_order` are provided. They are positional and check the order-record before transmitting.

```ruby
ib =  IB::Connection.new
ib.activate_plugin :order_prototypes, :symbols
ib.received =  true
ib.try_connection!
the_order =  Limit.order action: :buy, size: 100, price: 50, account: 'DU4035279'
the_contract = IB::Symbols::Stocks.wfc

ib.place_order the_order, the_contract
 => 41                     # assigns next_local_id and transmits
the_order.limit_price = 51
ib.modify_order the_order, the_contract
 => 41                     # same local_id, so the order is amended
ib.cancel_order the_order.local_id
 => [41]                    # the ids which were cancelled
```

* `place_order` refuses an order which already carries a `local_id` -- that order is working already and has to be modified instead. It also refuses to run when `next_local_id` is not known, i.e. when no connection has been established yet.
* `modify_order` requires a `local_id` and retransmits the order.
* `cancel_order` takes any number of local_ids and sends a `:CancelOrder`-message for each.

With `received = true` the answers are collected, so they can be inspected:

```ruby
> ib.received[:OpenOrder].to_human
 => ["<OpenOrder: <Stock: WFC USD> <Order: LMT GTC buy 100  @ 51.0 Submitted #41/1699720617 from 2000/DU4035279 fee: 0.0>>"]
> ib.wait_for 5, :OrderStatus
 => true
> ib.received[:OrderStatus].first.to_human
 => "<OrderState: Submitted #41/1699720617 from 2000 filled 0.0/100.0 at 0.0/0.0 >>"
```

`wait_for` waits one second by default; the first argument raises that limit. To process the answers as they arrive, use `subscribe` instead, as described in [Request-ID](message_request_id.html).

## Preview and Place

To review the impact of an order without trading, `what_if: true` is added to the order. The order is registered as `PreSubmitted` and never reaches the market, while the margin values are fed back.

```ruby
ib =  IB::Connection.new
ib.activate_plugin :order_prototypes, :symbols
ib.received =  true
ib.try_connection!
ib.send_message :PlaceOrder, contract: IB::Symbols::Futures.mini_dax,
                             order: Adaptive.order(size: 1, price: 18000, what_if: true,
                                                   account: 'DU4035279'),
                             local_id: ib.next_local_id
 => 42
ib.wait_for 5, :OpenOrder
 => true
ib.received[:OpenOrder].to_human
 => ["<OpenOrder: <Future: DAX (1) 20240920 EUR> <Order: LMT GTC buy 1  @ 18000.0 PreSubmitted #42/1699720618 from 2000/DU4035279 Adaptive fee: 0.8>>"]
ib.received[:OpenOrder].first.order.init_margin.to_f
 => 8146.61
ib.received[:OpenOrder].first.order.equity_with_loan.to_f
 => -0.8
```

`init_margin`, `maint_margin` and `equity_with_loan` of an order are delegated to the `*_after` values of its `OrderState`, which are decimals. The server only fills them for what-if orders, so the records of live orders report them as zero. `Account#preview` and the margin check are described in [Preview and Margin Impact](order_preview.html).

{% include note.html content= "`Connection#place_order` takes order and contract as positional arguments. The `advanced-account` plugin adds a keyword-based `place_order` to `IB::Account`, which also keeps the order-records: [Placing Orders (advanced)](order_workflow.html)." %}
