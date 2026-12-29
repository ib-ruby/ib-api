---
title: Overview
tags: [account]
keywords: accounts, account values, portfolio values, positions, summary
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: account_overview.html
folder: account
---
<div class="bs-callout bs-callout-info">
To use the features described, activate the <em>managed-accounts</em> plugin

<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin 'managed-accounts'
ib.activate_managed_accounts!
ib.initialize_managed_accounts!
ib.get_account_data
</pre>
</div>

## Account Summary

The quickest way to a number is the summary request. `:RequestAccountSummary` names the tags of interest and the TWS answers with one `:AccountSummary` message per account and tag.

```ruby
> ib = IB::Connection.current
> tags = %w( NetLiquidation InitMarginReq DayTradesRemaining )
> sub = ib.subscribe(:AccountSummary) { |msg| puts msg.to_human }
> request_id = ib.send_message :RequestAccountSummary, tags: tags.join(',')
  <AccountValue: DU167348, <InitMarginReq=49838.14 EUR>
  <AccountValue: DU167348, <NetLiquidation=926441.24 EUR>
  <AccountValue: DU167349, <DayTradesRemaining=-1 USD>
> ib.send_message :CancelAccountSummary, id: request_id
  => true
> ib.unsubscribe sub
```

`group:` defaults to `"All"`, which reports every account the login can see. Pass an account id to limit the answer to one. The request needs a server version of at least 207.

## Account and Portfolio Values

The summary request answers once. The `managed-accounts` plugin keeps the data on the account objects instead, so that positions, margins and currencies can be read repeatedly without asking again.

```ruby
ib = IB::Connection.new
ib.activate_plugin 'managed-accounts'
#--> W: Workflow::  -> gateway_mode           (the plugin activates the account list)
ib.initialize_managed_accounts!
#--> W: Workflow:: gateway_mode -> account_based_operations
ib.get_account_data                           # populates ib.clients

#  or for a single account
u = ib.clients.first
ib.get_account_data u
```

`get_account_data(*accounts)` takes account ids, `IB::Account` objects or nothing at all. It requests the accounts one after another -- concurrent requests cancel each other on the server -- waits up to ten seconds for the `AccountDownloadEnd` message and raises `IB::Error` if nothing arrived. Accounts updated less than 170 seconds before are left alone and only reported in the log, so calling it at the top of a loop is cheap.

{% include note.html content="The values are held in memory for the lifetime of the process. Nothing is written to disk; see [Models and Persistence](database_overview.html)." %}

Positions come back as `IB::PortfolioValue` records, one per holding, each linked to its contract:

```ruby
> puts u.portfolio_values.as_table
┌────────────┬──────────────────────────┬──────┬─────────┬──────────┬───────────┬────────────┬──────────┐
│            │                          │ pos  │ entry   │ market   │ value     │ unrealized │ realized │
╞════════════╪══════════════════════════╪══════╪═════════╪══════════╪═══════════╪════════════╪══════════╡
│ DU4035276  │ Future: DAX 20260919 EUR │   -1 │ 18399.6 │ 18729.68 │ -18729.68 │    -330.08 │          │
│ DU4035276  │ Stock: DBK EUR IBIS      │  800 │  10.511 │   15.296 │   12236.8 │     3828.0 │          │
│ DU4035276  │ Stock: F USD NYSE        │  500 │  14.204 │    13.45 │    6725.0 │    -377.05 │          │
│ DU4035276  │ Stock: TLT USD NASDAQ    │ -200 │  90.772 │    93.51 │  -18702.0 │    -547.56 │          │
└────────────┴──────────────────────────┴──────┴─────────┴──────────┴───────────┴────────────┴──────────┘

> puts u.contracts.to_human
  <Future: DAX 20260919 EUR>
  <Stock: DBK EUR IBIS>
  <Stock: F USD NYSE>
  <Stock: TLT USD NASDAQ>
```

`account_values` holds one `IB::AccountValue` per reported tag and currency:

```ruby
> u.account_values.size
  => 234
> u.account_values.map(&:key).uniq.first(8)
  => ["AccountType", "AccountCode", "AccountReady", "Cushion", "DayTradesRemaining",
      "DayTradesRemainingT+1", "LookAheadNextChange", "AvailableFunds"]
```

{% include tip.html content="In the [console](console.html) the array expansion lets you write `u.account_values.keys` for `u.account_values.map(&:key).uniq`. That shortcut exists only there; scripts need the `map`." %}

## Picking Out a Value

`account_data_scan` searches by key and, if given, by currency. It comes from the `advanced-account` plugin:

```ruby
> puts u.account_data_scan( /MaintMarginReq$/ ).map(&:to_human)
  <FullMaintMarginReq=44052.56 EUR>
  <LookAheadMaintMarginReq=44052.56 EUR>
  <MaintMarginReq=44052.56 EUR>
> u.account_data_scan( /TotalCashBalance$/, 'USD' ).first.value
  => 12043.77
```

`base_currency`, `currency_balance` and the order methods of the same plugin are described in [Account-based Operations](account_based_operations.html).
