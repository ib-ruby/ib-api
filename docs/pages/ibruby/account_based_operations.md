---
title: Account-based Operations
tags: [account]
keywords: accounts, advisor, clients, portfolio values, positions, orders
last_updated: December 26, 2026
summary: "Working with the accounts a TWS/Gateway login has access to."
sidebar: ibruby_sidebar
permalink: account_based_operations.html
folder: ibruby
---

The plugins of the previous section turn the message exchange into work on accounts: which accounts does this login see, what do they hold, and how is an order placed for one of them.

```ruby
require 'bundler/setup'
require 'ib-api'

ib = IB::Connection.new host: 'localhost:7496'
ib.activate_plugin :managed_accounts
ib.activate_managed_accounts!        # connects and reads the account list
ib.initialize_managed_accounts!
ib.get_account_data
```

After that the accounts are `ib.clients`, and the connection itself stays reachable as `ib` or `IB::Connection.current`.

## Advisor and Users

In a financial-advisor setup one account controls several user accounts:

```ruby
> ib = IB::Connection.current
> ib.advisor.to_human
  => "<demo_advisor DF167347>"
> puts ib.clients.to_human
  <demo_user DU167348>
  <demo_user DU167349>
> ib.fa?
  => true
```

In single-user mode the advisor and the only client are the same account:

```ruby
> ib.advisor.to_human
  => "<user U1274612>"
> ib.clients.to_human
  => ["<user U1274612>"]
```

`clients` returns the accounts of type user; `advisor` returns the first account, which is the advisor in an advisor setup. `IB::Account#to_human` prefixes `demo_` for accounts of a paper-trading environment.

## Account and Portfolio Data

`get_account_data` accepts account ids, `IB::Account` objects, an array of either, or nothing at all, in which case it reads every client.

```ruby
ib.get_account_data                          # all clients
ib.get_account_data 'DU167348'
ib.get_account_data ib.clients[0,2]
```

It requests the data one account at a time -- parallel requests overwrite each other on the server -- and blocks until the `AccountDownloadEnd` message arrives or ten seconds have passed. Accounts updated less than 170 seconds ago are skipped and an `info` line is logged instead.

The result is stored on the account:

| Method | Content |
| ------ | ------- |
| `account_values` | the summary tags of `RequestAccountData`, one `IB::AccountValue` per tag |
| `portfolio_values` | one `IB::PortfolioValue` per position |
| `contracts` | the contracts of those positions |
| `orders` | the orders currently assigned to the account |

```ruby
> account = ib.clients.first
> puts account.portfolio_values.to_human
  <PortfolioValue: Pos=-8 @ 0.0;Value=0.0;PNL=<Option: BOSS 20210416 put 33.0 DTB EUR>>
  <PortfolioValue: Pos=-4 @ 0.0;Value=0.0;PNL=<Option: STM 20210416 put 30.0 DTB EUR>>
```

`account_data_scan` searches the account values by key and optionally by currency. It is contributed by `advanced-account`:

```ruby
> account.account_data_scan(/NetLiquidation$/)
> account.account_data_scan(/TotalCashBalance/, 'AUD')
```

## Placing Orders

The `IB::Order` object is the centre of the process. It is passed along the whole life cycle and keeps its history in `OrderState` objects.

A new order is created from a prototype and then handed to an account. The steps after the first one only need the order.

```ruby
> account  = ib.clients.first
> contract = IB::Symbols::Stocks.msft
> order    = IB::Limit.order size: 100, price: contract.market_price - 1, action: :buy
> order.to_human
  => "<Order: LMT GTC buy 100.0  @ 201.33 New #/ from >"
```

| Call | Purpose |
| ---- | ------- |
| `account.preview order:, contract:` | send a what-if order, return the answered order |
| `account.add order:, contract:`     | send the order |
| `account.add order:, contract:, margin: 0.1` | send it only if the forecast leaves 10 % of the equity free |
| `account.modify order:`             | change an order that is out at the broker |
| `account.close order:`              | close the position the order belongs to |
| `account.cancel order:`             | cancel it |

`add` is the method, `place` and `place_order` are aliases of it. `close` reads the position from `portfolio_values` and sends a new order of the opposite sign. A `total_quantity` whose absolute value is below 1 is read as a ratio, so `0.5` closes half of the position, and `reverse: true` doubles the size, which turns the position into its opposite. `close` forwards `margin:` to the order it sends.

```ruby
> account.preview( order: order, contract: contract ).order_state.forecast
  => {:init_margin=>0.1344327e5, :maint_margin=>0.1168288e5,
      :equity_with_loan=>0.118936284e7, :commission=>nil,
      :commission_currency=>"USD", :warning=>""}

> account.add order: order, contract: contract
> account.cancel order: order
```

An order may also be cancelled without an account, by local id:

```ruby
ib.cancel_order order.local_id
```

{% include note.html content="`Account#add` takes keyword arguments. `Connection#place_order order, contract` is a different method and takes positional ones. See [IB-Connection](connection.html#placing-orders)." %}

## Locating an Order

`locate_order` returns the one active order matching the criteria, or `nil`. Its default status filter is `/ubmitted/`, which matches both `Submitted` and `PreSubmitted`, so a cancelled order drops out of the result on its own.

```ruby
> account.orders
  => []
> stock = IB::Stock.new( symbol: 'DBK', currency: 'EUR' ).verify.first
> account.place contract: stock, order: IB::Limit.order( action: :buy, price: 10, size: 100 )
  => 4
> account.locate_order( contract: stock ).to_human
  => "<Order: LMT GTC buy 100.0  @ 10.0 Submitted #4/743282540 from 2000/DU167348>"

> account.cancel order: account.locate_order( contract: stock )
> account.locate_order( contract: stock, status: nil ).to_human
  => "<Order: LMT GTC buy 100.0  @ 10.0 Cancelled #4/743282540 from 2000/DU167348>"
> account.locate_order contract: stock
  => nil
```

Every `preview`, `place` or `modify` appends another `IB::Order` to `Account#orders`, but only the last one is live, which is what `locate_order` returns. To find orders regardless of status, search the array yourself:

```ruby
account.orders.find_all { |o| o.order_state.status =~ /ubmitted/ }
```

`locate_order` also accepts `local_id:`, `perm_id:` and `order_ref:`. Where several are given, `local_id` wins.
