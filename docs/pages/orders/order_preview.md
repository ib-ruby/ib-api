---
title:  Preview and Margin Impact
tags: [orders]
keywords: orders, messages
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: order_preview.html
folder: order
---
<div class="bs-callout bs-callout-info">
To use the features described, activate the <em>advanced-account</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :advanced_account
ib.initialize_managed_accounts!
</pre>

in your scripts. Loading `advanced-account` activates `managed-accounts` as well, and switches the connection to the `account_based_operations` state.
</div>

## IB::Account#preview

The TWS displays the margin impact of an order in its _Order -> Preview_ dialog. `IB::Account#preview` offers the same for the API:

```ruby
account.preview order: {IB::Order}, contract: {IB::Contract}
 => <Order: LMT GTC buy 1  @ 5800.0 PreSubmitted #/1654228057 from 2000/DU4035279 fee: 0.8>
```

Behind the scenes the `what_if` flag of the order is set and the order is placed the usual way. The answer arrives as an `OpenOrder`-message; `preview` waits for it -- two seconds at most -- and returns its order-record, with `local_id` erased and `what_if` reset, so the returned object is ready for a subsequent placement. When the order is not answered, an `IB::SymbolError` is raised.

The order which is passed in is modified on the way: `what_if` is set, the `contract` is taken off it -- only the `con_id` qualifies it -- and it keeps the `local_id` of the preview request. Use the **returned** order, not the one handed in. `Account#add` and `Account#close` call `preview` themselves when a `margin:` is given, and they undo all three traces in an `ensure`; without that the order which follows the check would go out as a what-if and never be placed.

## Margin Impact

Estimating the margin impact of a limit order for an S&P 500 Mini-Future:

```ruby
> ib =  IB::Connection.current
> the_order =  IB::Limit.order size: 1, price: 5800
> the_contract = IB::Symbols::Futures.es
> preview = ib.clients.first.preview order: the_order, contract: the_contract
 => <Order: LMT GTC buy 1  @ 5800.0 PreSubmitted #/1654228057 from 2000/DU4035279 fee: 0.8>
> preview.local_id
 => nil
> preview.order_state
 => #<IB::OrderState:0x000075170d1463f8
     @attributes=
      {local_id: 51,
       perm_id: 1654228057,
       parent_id: 0,
       client_id: 2000,
       status: "PreSubmitted",
       warning_text: "",
       average_price: 0.0,
       price: 0.58e4,
       init_margin_before: 0.53169e5,
       maint_margin_before: 0.44411e5,
       equity_with_loan_before: 0.70843e5,
       init_margin_change: 0.2257469e5,
       maint_margin_change: 0.1350285e5,
       equity_with_loan_change: -0.206e1,
       init_margin_after: 0.7574369e5,
       maint_margin_after: 0.5791385e5,
       equity_with_loan_after: 0.7084094e5,
       commission: 0.8e0,
       commission_currency: "USD",
       ...}>
```

`OrderState` keeps the impact as a before/change/after triple, so the plain accessors of the order expose the resulting values only:

```ruby
> preview.init_margin
 => 0.7574369e5
> preview.init_margin_after
NoMethodError (undefined method `init_margin_after' for an instance of IB::Order)
> preview.order_state.forecast
 => {init_margin: 0.7574369e5,
     maint_margin: 0.5791385e5,
     equity_with_loan: 0.7084094e5,
     commission: 0.8e0,
     commission_currency: "USD",
     warning: ""}
```

`forecast` is the summary of what the what-if order answered -- `init_margin` and `maint_margin` are the `*_after` values of the record, `equity_with_loan` the account they were calculated against. Margin values arrive exclusively for what-if orders -- the records of live orders report zeros -- so an order which was not previewed has nothing to report here. The gem kept the misspelled `forcast` as an alias for older callers.

## Margin As A Condition of Placing

Margin values are not only interesting after the fact; `Account#add` can refuse the transmission when the forecast does not leave enough room. The parameter is the share of the equity which has to stay free.

```ruby
> ib =  IB::Connection.current
> the_order =  IB::Limit.order size: 100, price: 10
> ford =  IB::Stock.new symbol: 'F'
> ib.clients.first.add order: the_order, contract: ford, margin: 0.25
```

`margin: 0.25` demands that at least 25 % of the equity with loan stays untied, i.e. that `init_margin / equity_with_loan` stays below 0.75. Before the order goes out, `preview` is sent for it and the answer is measured:

```
I: Margin OK -- utilization 0.0 % of <Order: LMT GTC buy 100  @ 10 New /#/ from >
```

When the buffer is not there, an `IB::SymbolError` is raised and nothing is transmitted:

```
Margin requirements not met -- utilization 91.2 % leaves less than 25 % buffer for <Order: LMT GTC buy 100  @ 10 New /#/ from >
```

An empty forecast is not judged. When `equity_with_loan` is 0 -- which paper accounts report regularly, and which is also what an unanswered what-if leaves behind -- the log reads `Cannot check the margin requirements -- TWS sent an empty forecast` and the order is transmitted. Refusing on a 0/0 division would block every order of an account whose margins are not calculated at all.

`Account#close` takes and forwards `margin:`, so the closing order of a position is guarded in the same way. Without the parameter neither method sends a what-if first.

{% include tip.html content= "The workflow which uses `preview`, `place`, `modify` and `cancel` on an account is described in [Placing Orders (advanced)](order_workflow.html)." %}
