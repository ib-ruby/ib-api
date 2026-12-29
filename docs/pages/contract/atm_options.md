---
title: Option-Chains
tags: [case-study]
keywords: contract, option
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: atm_options.html
folder: contract
---

<div class="bs-callout bs-callout-info">
To use the features described below, activate the <em>option-chain</em> plugin


<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin 'option-chain'
</pre>
</div>

Here is a very common request:
Display five in-the-money- and five out-of-the-money options and their properties.

## Procedure

* Define an underlying and verify it
* Get the option chain and explore its strikes and expiries
* Get the _at-the-money_ option for all expiries
* Get _in-the-money_ options for all expiries
* Get _out-of-the-money_ options for all expiries
* Show Option-Greeks

## Define the Underlying

We use a liquid US-Stock:  Microsoft

```ruby
ib =  IB::Connection.new
ib.activate_plugin :option_chain, :symbols
m  = IB::Symbols::Stocks.msft.verify.first
m.con_id                 =>  272093
```
The same contract is predefined as `IB::Symbols::Stocks.msft_conid`, which selects Microsoft by its
con-id 272093. The options of a chain are instantiated from the symbol and the currency of the
underlying, so a chain is best requested from a contract which is defined by its symbol.

## Centerpiece: IB::Contract.option_chain
The method `option_chain` fires a `:RequestOptionChainDefinition`-message (the
`SecDefOptParamsRequest` of the API), waits for the `:OptionChainDefinition`-response and returns the
strikes or expiries as keys of a hash:

```ruby
def option_chain ref_price: :request, right: :put, sort: :strike, exchange: '', trading_class: nil
```

* `:ref_price` -- a numeric reference price. If it stays at `:request`, a `market_price`-request
  determines it. If no price can be obtained, the midpoint of the available strikes is used.
* `:right` -- `:put` (default) or `:call`.
* `:sort` -- `:strike` (default) keys the hash by strike, `:expiry` keys it by expiry in `%y%m`
  notation.
* `:exchange`, `:trading_class` -- kept for compatibility. The request sends the exchange of the
  underlying in the `futFopExchange`-field and does so for futures only; for stocks and indices that
  field stays empty. If IB reports chains for several exchanges, the one whose trading class equals
  the symbol of the underlying is preferred.

The definition is cached per contract, so a second call logs `using cached data` and does not ask
the TWS again. Only the monthly expirations -- the ones falling on the third Friday -- are evaluated,
weeklies are not part of the result.

```ruby
> z = m.option_chain
> z.keys.map(&:to_f)
 => [500.0, 505.0, 510.0, 515.0, 520.0, 525.0, 530.0, 535.0, 540.0, 545.0, 550.0, 555.0, 560.0, 565.0, 570.0, 575.0, 580.0, 585.0, 590.0, 595.0, 600.0]
> puts z[545.0].map(&:to_human)
<Option: MSFT 20270115 put 545.0 SMART USD>
<Option: MSFT 20270219 put 545.0 SMART USD>
<Option: MSFT 20270319 put 545.0 SMART USD>
<Option: MSFT 20270618 put 545.0 SMART USD>

> z = m.option_chain sort: :expiry
> z.keys
 => [2701, 2702, 2703, 2706]  ## => Expiry in Year/Month notation
> puts z[2702].map(&:to_human)
<Option: MSFT 20270219 put 500.0 SMART USD>
<Option: MSFT 20270219 put 505.0 SMART USD>
(...)
<Option: MSFT 20270219 put 600.0 SMART USD>

```
Both keys are plain values: floats for strikes, integers for expiries, so `z[545.0]` and `z[2702]`
are the lookups, and `z.keys.map(&:to_f)` normalises the strike list.

Call and Put Options are available through the `:right` parameter, which accepts `:put` and `:call`.

To fetch ATM, ITM and OTM options, the result set has to be reduced to the strikes which belong to
the current market price. This is done by `option_chain` itself, which accepts a block receiving the
strikes, grouped by their relation to the at-the-money strike. `atm_options`, `itm_options` and
`otm_options` are the predefined variants of this.

## Get at-the-money Options
Lets start simple: Get _At The Money_-Options and their properties.


`IB::Contract.atm_options` takes two optional parameters:

* `:ref_price` -- if set it selects the options with strike next to the specified value. Otherwise it
performs a `IB::Contract.market_price`-request and sets the `:ref_price` accordingly.

* `:right` -- `:call` or `:put`. `:put` is the default value.

Further parameters are passed on to `option_chain`. The result is always ordered by expiry:

```ruby
> msft_options = m.atm_options ref_price: 546.3
> msft_options.keys
 => [2701, 2702, 2703, 2706]
> msft_options[2701].map(&:to_human)
 => ["<Option: MSFT 20270115 put 545.0 SMART USD>"]
```
Without `ref_price:` the market price of the underlying is requested, so `m.atm_options` returns the
options whose strike is nearest to the current price of every single expiry.

{% include note.html content="`:RequestOptionChainDefinition` fetches any possible option.

`atm_options`, `otm_options` and `itm_options` return only valid options." %}


##  In-the-Money and Out-of-the-Money Options

If the strike of a Put-Option is above the market-price, the option is characterized as »In-the-Money«.
Therefore
```ruby
> msft_options = m.itm_options sort: :expiry
> puts msft_options[2701].map(&:to_human)
<Option: MSFT 20270115 put 545.0 SMART USD>
<Option: MSFT 20270115 put 550.0 SMART USD>
<Option: MSFT 20270115 put 555.0 SMART USD>
<Option: MSFT 20270115 put 560.0 SMART USD>
<Option: MSFT 20270115 put 565.0 SMART USD>
<Option: MSFT 20270115 put 570.0 SMART USD>

```
`itm_options` and `otm_options` accept `count:` (default 5) beside `right:`, `ref_price:`, `sort:` and
`exchange:`. The at-the-money strike is always included, so `count: 5` yields six strikes per expiry.
With `count: 2` the sample above reduces to `545.0, 550.0, 555.0`. Without `sort: :expiry` the hash is
keyed by strike instead, and each strike holds the option of every expiry.

The `greeks`-record of an option is fetched separately, as described in
[Option-Greeks](option_greeks.html). With `thread: true` the requests run in parallel:

```ruby
> msft_options[2701].map{ |o| o.request_greeks thread: true }.each( &:join )
> msft_options[2701].map{ |o| o.greek.implied_volatility.round(4) }
 => [0.2437, 0.2391, 0.2355, 0.2318, 0.2296, 0.2284]
```
Out-of-the-money Options work the same way -- for puts the strikes below the market price are the
out-of-the-money ones, and they are listed in descending order:

```ruby
> msft_options = m.otm_options sort: :expiry
> puts msft_options[2701].map(&:to_human)
<Option: MSFT 20270115 put 545.0 SMART USD>
<Option: MSFT 20270115 put 540.0 SMART USD>
<Option: MSFT 20270115 put 535.0 SMART USD>
<Option: MSFT 20270115 put 530.0 SMART USD>
<Option: MSFT 20270115 put 525.0 SMART USD>
<Option: MSFT 20270115 put 520.0 SMART USD>

```
For calls the two groups are mirrored: there `itm_options` selects the strikes below and
`otm_options` the strikes above the market price.

{% include tip.html content="If `count:` exceeds the number of strikes available on that side of the
at-the-money strike, an empty list is returned and the strikes offered are logged." %}
