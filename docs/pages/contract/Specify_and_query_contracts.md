---
title: Specify and Query Contracts
tags: [contract]
keywords: contracts, query, verify
last_updated: December 26, 2026
#summary: ""
sidebar: ibruby_sidebar
permalink: Specify_and_query_contracts.html
folder: contract
---

Any financial asset is an `IB::Contract`. It is defined by its _attributes_. The classes
derived from `IB::Contract` define their own default attributes, so in most cases only a
handful of them have to be specified.
```ruby
 c =  IB::Contract.new
 c.invariant_attributes
 => {con_id: 0, right: "", include_expired: false}
 s =  IB::Stock.new  symbol: 'GE'
 s.invariant_attributes
 => {symbol: "GE", con_id: 0, right: "", include_expired: false,
     sec_type: "STK", currency: "USD", exchange: "SMART"}

```
<small>*`invariant_attributes` returns the attributes of the contract, leaving out the timestamps (`created_at`, `modified_at`)</small>


Depending on the security-type different attributes are required to identify an asset.
To ease the access to most common assets ___IB-Ruby___ defines _default attributes_ (as shown above).




### Required Attributes


We create contracts to query the _TWS_ or to specify an asset to trade with.
These are
the basic requirements:

| Security | Necessary Attributes | Default Attributes | Occasionally Required Attributes |
| ------------------ | --------------------- | -------------------- | ----------------- |
| Stocks             | :symbol, :exchange, :currency      | exchange: 'SMART', :currency: 'USD'   | :primary_exchange, :trading_class |
| Forex              | (+)                             | exchange: 'IDEALPRO'     |                 |
| Future             | (+) :expiry                      |              | multiplier      |
| Option             | (+) :strike, :right               |              | multiplier, trading_class      |
| Contract           | :con_id,  :exchange   | exchange: 'SMART' |


Any contract is fully identified by its `con_id` and its `exchange`. If a `con_id` is present,
[Verify](Verify_contracts.html) uses these two attributes alone to query the _TWS_.

A `IB::Stock` may be defined by its `:symbol` and `:currency` or `:exchange`. In rare occasions, `:primary_exchange`  and `:trading_class`  have to be specified, too.



```ruby
 a =  IB::Stock.new symbol: 'aapl'
    # the _normal_ apple share, quoted in _USD_ and routed via _SMART_.
 a =  IB::Stock.new symbol: 'aapl', currency: 'CHF', primary_exchange: 'SIX'
    # the same company, quoted in swiss franc on the _SIX_ home exchange.
```

A `IB::Future` requires `:symbol`, `:exchange` and `:expiry`.

```ruby
 f= IB::Future.new symbol: 'ES', exchange: 'GLOBEX', expiry: 202103

```

An `IB::Option` needs the specification of `:symbol`, `:exchange`, `:strike`, `:right` and `:expiry`.
`strike` has to be greater than zero, `right` is `:call` or `:put`.

{% include tip.html content="`expiry` is the contract month or the last trading day, written as `YYYYMM` or `YYYYMMDD` - either as String or as Integer." %}

### RequestContractData

To verify the contract, a `:RequestContractData`-message is submitted to the _TWS_.
```ruby
 ib = IB::Connection.new
 ib.try_connection!
 ib.received = true                          # keep the incoming messages
 ib.send_message :RequestContractData, contract: some_contract

 # wait until the :ContractDataEnd message returned
 ib.wait_for :ContractDataEnd

 the_contract =  ib.received[:ContractData].first

```

If this is performed with the _Apple_-Stock, as defined above:
```ruby
 ib = IB::Connection.current
 ib.send_message :RequestContractData, contract: IB::Stock.new( symbol: 'AAPL' )
 ib.wait_for :ContractDataEnd
 ib.received[:ContractData].first.to_human
 => "<Contract <Stock: AAPL USD NASDAQ>   <ContractDetails  APPLE INC, --> NMS, /C/ Computers, /I/ Technology /SC/ Computers, ev_multiplier:0, md_size_multiplier:, min_tick:0.01, price_magnifier:1, sec_id-list:{ISIN: \"US0378331005\"}, valid exchanges: SMART,AMEX,NYSE,CBOE,PHLX,ISE,CHX,ARCA,ISLAND,DRCTEDGE,BEX,BATS,EDGEA,CSFBALGO,JEFFALGO,BYX,IEX,EDGX,FOXRIVER,PEARL,TPLUS1,NYSENAT,LTSE,MEMX,PSX; order types: ACTIVETIM,AD,ADJUST,ALERT,ALGO,ALLOC,AON,AVGCOST,BASKET,BENCHPX,COND,CONDORDER,DARKONLY,DARKPOLL,DAY,DEACT,DEACTDIS,DEACTEOD,DIS,GAT,GTC,GTD,GTT,HID,IBKRATS,ICE,IMB,IOC,LIT,LMT,LOC,MIT,MKT,MOC,MTL,NGCOMB,NODARK,NONALGO,OCA,OPG,OPGREROUT,PEGBENCH,POSTONLY,PREOPGRTH,REL,RPI,RTH,SCALE,SCALEODD,SCALERST,SNAPMID,SNAPMKT,SNAPREL,STP,STPLMT,SWEEP,TRAIL,TRAILLIT,TRAILLMT,TRAILMIT,WHATIF >>"

```


The response is an `IB::Messages::Incoming::ContractData` message. It holds any information about the successful request

```ruby
 z= ib.received[:ContractData].first
   #=> #<IB::Messages::Incoming::ContractData ...>
 z.contract
   #=> #<IB::Stock:0x00007f0e4a0b8ac0 ...>
 z.contract.to_human
 => "<Stock: AAPL USD NASDAQ>"
 z.contract_detail.long_name
 => "APPLE INC"

```

Beside the `request_id` the message provides just `contract`, `contract_detail` and `to_human`.
All other information is kept in the `IB::Contract` respectively in its `contract_detail` - property.

Usually `ContractData`-messages are just transfer containers used to initialize `IB::Contracts`.
For that purpose _**IB-Ruby**_ provides [Verify](Verify_contracts.html)

{% include links.html %}
