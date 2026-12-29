---
title: Get Historical Data
tags: [contract]
keywords: contracts, historical-data, eod
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: Historical_data.html
folder: contract
---
<div class="bs-callout bs-callout-info">
To use the <em>End of Day Historical Data</em> feature activate the <em>eod</em> plugin
<pre>
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :eod
ib.try_connection!
puts IB::Stock.new( symbol: :sie, currency: 'EUR' ).
         eod( start: Date.new(2024,7,1), duration: '10 D' ).last.to_human

&lt;Bar: (10.07.24)00:00:00 wap 175.522 OHLC 173.48 177.24 170.66 176.38 trades 20807 vol 1302308&gt;
</pre>
</div>

### Historical Data

The _historical data feature_ of the _TWS_ is invoked by sending a `:RequestHistoricalData`-Message.
Next the script has to listen for the `:HistoricalData`-Response.

The `eod`-method bundles the necessary steps to get _End of Day_-Data for specified date ranges. It is
provided by the `eod` plugin as an instance method of `IB::Contract`.

* `contract.eod( duration: '10 d' )`  gets closing price of the last 10 trading days.
* `contract.eod( duration: '10 w', start: Date.new(2019,3,14),
                     what: :historical_volatility )`  gets the historical volatility for the  10 weeks starting on March 14th 2019.

```ruby
contract.eod start: {a date}, to: {a date; Default: Date.today},
             duration: {string or integer},
             what: {symbol; Default: :trades },
             polars: {true|false; Default: false}
```

The duration is either specified as Integer - which implies days - or as a String with a unit
character: `"10 D"`, `"10 W"`, `"10 M"`. Whitespace is stripped and reinserted in front of the unit,
so `"10 d"`, `"10D"` and `"10d"` are equivalent. `W` and `M` fetch weekly respectively monthly bars.

The parameter `:what` specifies the kind of received data.

Valid values are the entries of `DATA_TYPES` (lib/ib/constants.rb):

* :trades, :midpoint, :bid, :ask, :bid_ask,
* :historical_volatility, :option_implied_volatility,
* :option_volume, :option_open_interest

>  `contract.eod` returns an array of `IB::Bar` objects unless they are preprocessed in a block.
>  In any case the bars are stored in the `bars`-property of the contract.

thus

``` ruby
> puts Symbols::Futures.mini_dax.eod( duration: 10 ).as_table
┌─────┬───────────────────────────┬─────────┬─────────┬─────────┬─────────┬────────┬─────────┬────────┐
│ Bar │ time                      │ open    │ high    │ low     │ close   │ volume │ wap     │ trades │
╞═════╪═══════════════════════════╪═════════╪═════════╪═════════╪═════════╪════════╪═════════╪════════╡
│ Bar │ 2024-06-27 00:00:00 +0200 │ 18300.0 │ 18438.0 │ 18259.0 │ 18369.0 │ 23372  │ 18369.5 │ 14833  │
│ Bar │ 2024-06-28 00:00:00 +0200 │ 18417.0 │ 18526.0 │ 18360.0 │ 18403.0 │ 28560  │ 18436.0 │ 18065  │
│ Bar │ 2024-07-01 00:00:00 +0200 │ 18471.0 │ 18632.0 │ 18427.0 │ 18490.0 │ 30485  │ 18512.4 │ 19796  │
│ Bar │ 2024-07-02 00:00:00 +0200 │ 18487.0 │ 18487.0 │ 18190.0 │ 18315.0 │ 33725  │ 18313.0 │ 20378  │
│ Bar │ 2024-07-03 00:00:00 +0200 │ 18348.0 │ 18569.0 │ 18348.0 │ 18547.0 │ 26490  │ 18470.9 │ 16228  │
│ Bar │ 2024-07-04 00:00:00 +0200 │ 18575.0 │ 18628.0 │ 18546.0 │ 18609.0 │ 14495  │ 18593.2 │ 9090   │
│ Bar │ 2024-07-05 00:00:00 +0200 │ 18602.0 │ 18821.0 │ 18572.0 │ 18614.0 │ 30408  │ 18693.9 │ 18529  │
│ Bar │ 2024-07-08 00:00:00 +0200 │ 18563.0 │ 18784.0 │ 18563.0 │ 18645.0 │ 22899  │ 18678.4 │ 14291  │
│ Bar │ 2024-07-09 00:00:00 +0200 │ 18637.0 │ 18656.0 │ 18361.0 │ 18369.0 │ 29256  │ 18493.6 │ 18122  │
│ Bar │ 2024-07-10 00:00:00 +0200 │ 18411.0 │ 18611.0 │ 18371.0 │ 18566.0 │ 21611  │ 18489.1 │ 13335  │
└─────┴───────────────────────────┴─────────┴─────────┴─────────┴─────────┴────────┴─────────┴────────┘
```

### Export to Polars Dataframes

If `polars: true` is specified in the method call, the response is stored as a `Polars::DataFrame`
instead of an array of `IB::Bar`-objects.

Polars is not a dependency of _IB-Ruby_; it is an optional gem which has to be installed on its own:
`gem install polars`. For further processing: https://github.com/ankane/polars-ruby
                                            https://pola-rs.github.io/polars/py-polars/html/index.html

```ruby
 > puts  IB::Stock.new( symbol: :iwm ).eod( start: Date.new(2019,10,9), duration: 3, polars: true )
 => shape: (3, 8)
 ┌────────────┬────────┬────────┬────────┬────────┬────────┬─────────┬────────┐
 │ time       ┆ open   ┆ high   ┆ low    ┆ close  ┆ volume ┆ wap     ┆ trades │
 │ ---        ┆ ---    ┆ ---    ┆ ---    ┆ ---    ┆ ---    ┆ ---     ┆ ---    │
 │ date       ┆ f64    ┆ f64    ┆ f64    ┆ f64    ┆ i64    ┆ f64     ┆ i64    │
 ╞════════════╪════════╪════════╪════════╪════════╪════════╪═════════╪════════╡
 │ 2019-10-08 ┆ 148.62 ┆ 149.37 ┆ 146.11 ┆ 146.45 ┆ 156625 ┆ 146.831 ┆ 88252  │
 │ 2019-10-09 ┆ 147.18 ┆ 148.0  ┆ 145.38 ┆ 145.85 ┆ 94337  ┆ 147.201 ┆ 51294  │
 │ 2019-10-10 ┆ 146.9  ┆ 148.74 ┆ 146.87 ┆ 148.24 ┆ 134549 ┆ 147.792 ┆ 71084  │
 └────────────┴────────┴────────┴────────┴────────┴────────┴─────────┴────────┘
```

### Examples

* Retrieve close prices of the last ten days.

```ruby
IB::Symbols::Index.stoxx.eod( duration: '10 d' ){ |r| r.close  }
```

* Get  price-ranges  of the last ten days.

```ruby
IB::Symbols::Index.stoxx.eod( duration: '10 d' ){ |r| r.high - r.low  }
```



* Get close prices for General Electric between Jun 15 and Jun 21 2015

``` ruby
IB::Stock.new( symbol: 'GE' )
         .eod( start: Date.new(2015,6,15), to: Date.new(2015,6,21) )
         .map( &:close )
         .join( " : " )
=> "26.19 : 26.17 : 26.24 : 26.18"
```

* Get Overnight Gaps for the stock

``` ruby
 yesterdays_close = nil
IB::Stock.new( symbol: 'GE').
          eod( start: Date.new(2010,6,15), duration: 10 ) do |r|
                z= if  yesterdays_close.nil?
                        0
                   else
                        (yesterdays_close - r.open).abs
                   end
                 yesterdays_close = r.close
                 z        #   return value
          end.join( " : " )
=> "0 : 0.08 : 0.02 : 0.0 : 0.01 : 0.03 : 0.03 : 0.1 : 0.04 : 0.03"
```
The close of each day is stored in `yesterdays_close` and passed to the next iteration. As the block
is executed once per bar, `yesterdays_close` has to be initialised outside of the block.


* Get the daily median of Implied Volatilities

``` ruby
ge = IB::Stock.new symbol: :ge
ge.eod( duration: 10, what: :option_implied_volatility).
   map{ |x| ((x.high + x.low)/2).round 3 }
=> [0.434, 0.425, 0.437, 0.442, 0.441, 0.436, 0.491, 0.491, 0.491, 0.494]
```


* Save historical data as csv file

The `eod` plugin provides `to_csv` and `from_csv`. Both work on the `bars`-property of the contract
and use a file named after the symbol as default.

```ruby
 ge = IB::Stock.new( symbol: :ge )
 ge.eod( duration: '200 D' )
 ge.to_csv         # writes the ohlc-data to ge.csv
```

The first line of the file contains the headers, which are taken from the bars:

```
time,open,high,low,close,volume,wap,trades
```

To read a file back into a contract:

```ruby
 ge = IB::Stock.new( symbol: :ge )
 ge.from_csv       # reads ge.csv into ge.bars
 ge.bars.size      => 200
```

The values are taken from the file as they are written there, so the attributes of such bars are
Strings; convert them before calculating.

{% include tip.html content= "A script is also included in the [Examples-Section](https://github.com/ib-ruby/ib-examples/blob/main/contract/create-eod-csv-file)" %}

{% include links.html %}
