---
title: Verify Contracts
tags: [contract]
keywords: contracts, verify
last_updated: December 26, 2026
#summary: ""
sidebar: ibruby_sidebar
permalink: Verify_contracts.html
folder: contract
---

<div class="bs-callout bs-callout-info">

Activate the `verify` plugin to use this feature

<pre>
require 'ib-api'
ib= IB::Connection.new            # Connect to the TWS
ib.activate_plugin 'verify'       # Activate the Plugin
ib.try_connection!
puts IB::Stock.new( symbol: 'T' ).verify.as_table

┌───────┬────────┬──────────┬──────────┬───────────────┬──────────┐
│       │ symbol │ con_id   │ exchange │ trading-class │ currency │
╞═══════╪════════╪══════════╪══════════╪═══════════════╪══════════╡
│ Stock │ T      │ 37018770 │  SMART   │       T       │   USD    │
└───────┴────────┴──────────┴──────────┴───────────────┴──────────┘

</pre>

</div>

### Contract#verify
To ease the process of verification of given contract-attributes, the `verify` plugin extends
`IB::Contract` by a handy instance method

```ruby
def verify thread: nil, &b
```

```ruby
  w =  IB::Symbols::Stocks.wfc
  w.con_id                       => 0
  ww = w.verify.first
  ww.con_id                      => 10375
  ww.contract_detail.long_name   => "WELLS FARGO & CO"
```

`Contract#verify` sends a `:RequestContractData`-Message, waits for the `:ContractDataEnd`-response
and collects the `IB::Contracts` which are reported by the _TWS_. The contracts are returned as a
new Array, the contract which is querying stays untouched.

An empty Array is returned if the _TWS_ does not know the asset. If no response arrives at all, an
`IB::VerifyError` is raised.

Passing `thread: true` performs the queries asynchronously; in this mode the method returns the
`Thread` which is doing the work.

```ruby
  threads =  IB::Symbols::W500.map{ |c| c.verify( thread: true ) }
  threads.each( &:join )
```

{% include note.html  content="`Contract#verify` queries the TWS for a valid contract and __returns the response as new object__." %}



### Manipulations of the response

`Contract#verify` accepts a block. The block is called with each contract of the _TWS_-response;
whatever it returns is collected instead of the contract. Contracts for which the block returns
`nil` are dropped, so the `compact` below is just a safeguard.

```ruby
 f =  IB::Symbols::Futures.mini_dax.merge expiry: ''   #  unset expiry
 dax_con_ids =  f.verify do |c|
     { c.expiry => c.con_id } if c.last_trading_day =~ /#{Date.today.year}/
   end.compact
 => [{"20260918"=>540729524}, {"20261218"=>540729531}]
```
{% comment %}
{% include links.html %}
{% endcomment %}
