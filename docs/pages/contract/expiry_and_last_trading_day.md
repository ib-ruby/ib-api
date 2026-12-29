---
title: Expiry vs. Last-Trading-Day
tags: [contract]
keywords: contracts, attributes, expiry
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: expiry_and_last_trading_day.html
folder: contract
---

Derivatives are identified by `:last_trading_day` rather than by an expiry month, see the
[IB-Release Notes](https://www.interactivebrokers.com/en/index.php?f=13983). The date which the
_TWS_ reports as the real expiration date is kept in `:real_expiration_date`, a property of
`IB::ContractDetail` - not of the `IB::Contract` itself.

**_IB-Ruby_** still uses `:expiry` to query Options and Futures. However, the  `:last_trading_day` directive is supported as well. `:expiry` is addressed via `YYYYMM` or `YYYYMMDD`, either as String or as Integer. `:last_trading_day`
uses the String-representation of a `Date`-Object: `"YYYY-MM-DD"`.

The response of the _TWS_ is stored in `last_trading_day` (Contract) and in `real_expiration_date`
(ContractDetail). `Contract#expiry` returns the `last_trading_day` without its dashes as soon as it is
present, otherwise the `expiry` which has been specified.

```ruby
> the_contract = IB::Option.new symbol: 'SPY', right: :put, strike: 330, currency: 'USD', exchange: 'SMART', expiry: 202012
> the_contract.to_human                    => "<Option: SPY 202012 put 330.0 SMART USD>"
> the_contract.last_trading_day            => ""
> the_contract.verify.size                 => 68
> the_contract.verify.first.last_trading_day => "2020-12-18"

> spy =  IB::Option.new symbol: 'SPY', last_trading_day: "2020-12-18", right: :put, strike: 330, currency: 'USD', exchange: 'SMART'
> spy.verify.size                          => 1
> spy.to_human                             => "<Option: SPY 20201218 put 330.0 SMART USD>"
```

{% include note.html content="`verify` is provided by the [verify](Verify_contracts.html)-plugin" %}

```ruby
> IB::Option.new symbol: 'GE', strike: 15, expiry: 202101, exchange: 'SMART'
```
covers all options expiring in January 2021. Querying this contract with
[Contract#verify](Verify_contracts.html) returns the Call- and the Put-option with a strike at 15$.

```ruby
 >  ge_options = IB::Option.new( symbol: 'GE', strike: 15, expiry: 202101, exchange: 'SMART'  ).verify
 >  ge_options.size      => 2
 >  ge_options.map( &:to_human )
  => ["<Option: GE 20210115 call 15.0 SMART USD>", "<Option: GE 20210115 put 15.0 SMART USD>"]
 >  ge_options.map( &:expiry )                => ["20210115", "20210115" ]
 >  ge_options.map( &:last_trading_day )      => ["2021-01-15", "2021-01-15"]
```
