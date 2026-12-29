---
title: Watchlists
tags: [symbols]
#keywords: contracts, historical-data, eod
last_updated: December 26, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: watchlists.html
folder: contract
---
The GUI-version of the TWS organizes symbols in different pages (Watchlists).

**_IB-Ruby_** uses the same concept to organize contracts, to speed up access to them and to support
research and systematic trading efforts. A watchlist is called a *collection*: a module which is
extended with `Enumerable` and provides `each`, so it behaves like an ordinary collection of
contracts and can be traversed, filtered and sorted. This feature lives entirely in the filesystem –
a collection is a single editable YAML file – so no database and no additional dependency is needed.

### Prerequisites

The `symbols`-plugin has to be activated
```ruby
require 'ib-api'
ib =  IB::Connection.new
ib.activate_plugin :symbols
```
{% include tip.html content="`activate_plugin` replaces `_` by `-` and loads `plugins/ib/<name>.rb`, so `:spread_prototypes` and `'spread-prototypes'` address the same plugin." %}

By default, collections reside in the `symbols`-directory of the **_ib-api_**-source. This can be changed anytime through

```ruby
 IB::Symbols.set_origin '.'  # (a valid path, either relative or absolute)
  => #<Pathname:.>
 IB::Symbols.set_origin( "." ).realpath
  => #<Pathname:/home/ubuntu/workspace/ib-ruby/bin>
```
`set_origin` accepts a directory; missing directories are created, unreadable ones terminate the program.

## Symbol Collections

Everything is kept elementary: collections are stored as editable YAML files.

The CRUD Cycle

```
 IB::Symbols.allocate_collection :Demo
  => IB::Symbols::Demo            # the module and the file symbols/demo.yml are created
 IB::Symbols::Demo.add_contract :uso , IB::Stock.new( symbol: 'USO'  )
  => 235                         # returns the count of written bytes to the file
 IB::Symbols::Demo.uso.to_human   # returns the stored contract
  => "<Stock: USO USD SMART>"
 IB::Symbols::Demo.add_contract :ford , IB::Stock.new( symbol: 'F'  )
  => 465
 IB::Symbols::Demo.all
	=> [:ford, :uso]               # lists all stored contracts
 IB::Symbols::Demo.remove_contract :uso
 IB::Symbols::Demo.all
  => [:ford]
 IB::Symbols::Demo.purge_collection  # deletes the file and erases contracts kept in memory
	=> nil

 IB::Symbols::Demo.all
  => []
```
`add_contract` stores the [`essential`](contract_merge_and_essential.html) representation of the
contract, so entries stay small and stay valid. Keys are kept exactly as they are passed in: a
`Symbol` is retrieved by name, any other object by its own value.

## Using the Collection to Trade Complex Contracts

Any `IB::Contract` can be stored in a collection. The composition of suitable contracts and their
trading can be separated, using collections as handy contract stores.

If, for instance, trading ideas for several scenarios have been worked out, collections act as
simple and transparent stores for them, and the stored trading concepts can be transmitted
whenever an occasion arises. (The [spread prototypes](spreads.html) below require the
`spread-prototypes` plugin.)

```ruby
 bear =  IB::Symbols.allocate_collection :BearishScenario
 bear.add_contract :bear_spread_3000_2400,
        IB::Vertical.build( from: IB::Symbols::Index.stoxx, right: :put,
                            sell: 3000, buy: 2400, expiry: 202701 )
 neutral =  IB::Symbols.allocate_collection :NeutralScenario
 neutral.add_contract :defensive_straddle,
        IB::Straddle.build( from: IB::Symbols::Index.stoxx, strike: 3200, expiry: 202701 )
```

Both entries keep their description, which is part of the contract:

```ruby
 bear.bear_spread_3000_2400.to_human
  => "<Vertical ESTX50 put(-1 :3000.0 |+|1 :2400.0 )[Jan 2027]>"
 neutral.defensive_straddle.to_human
  => "<Straddle ESTX50(3200.0)[Jan 2027]>"
```

## Option Chains

As collections are `Enumerable`, they can be filled from any request which returns contracts –
an option chain, for example – and afterwards be explored without asking the TWS again.

First read an option chain into the collection

```ruby
 IB::Symbols.allocate_collection :Test
 IB::Symbols::Options.ibm_lazy_strike.verify.each do | option |
   IB::Symbols::Test.add_contract option.strike.to_i, option
 end
```

29 Options are stored in the collection. As `add_contract` is called with the strikes converted to
integers, the strikes become the keys of the collection.

They can be inspected and manipulated as comfortably as ordinary arrays:
```ruby
 IB::Symbols::Test.size                           => 29
 IB::Symbols::Test.first.to_human
  => "<Option: IBM 20270115 put 100.0 SMART USD>"
 IB::Symbols::Test.map &:strike
  => [100.0, 105.0, 110.0, 115.0, 120.0, 125.0, 130.0, 135.0, 140.0, 145.0, 150.0, 155.0, 160.0, 165.0, 170.0, 175.0, 180.0, 185.0, 190.0, 195.0, 200.0, 210.0, 220.0, 230.0, 80.0, 85.0, 90.0, 95.0, 75.0]
 IB::Symbols::Test[100].to_human
  => "<Option: IBM 20270115 put 100.0 SMART USD>"
 IB::Symbols::Test.find{| x | x.strike == 130 }.to_human
  => "<Option: IBM 20270115 put 130.0 SMART USD>"
 puts IB::Symbols::Test.find_all {| x | x.strike > 130 && x.strike < 190 }.map(&:to_human).join "\n"
		<Option: IBM 20270115 put 135.0 SMART USD>
		<Option: IBM 20270115 put 140.0 SMART USD>
		<Option: IBM 20270115 put 145.0 SMART USD>
		<Option: IBM 20270115 put 150.0 SMART USD>
		<Option: IBM 20270115 put 155.0 SMART USD>
		<Option: IBM 20270115 put 160.0 SMART USD>
		<Option: IBM 20270115 put 165.0 SMART USD>
		<Option: IBM 20270115 put 170.0 SMART USD>
		<Option: IBM 20270115 put 175.0 SMART USD>
		<Option: IBM 20270115 put 180.0 SMART USD>
		<Option: IBM 20270115 put 185.0 SMART USD>
 puts IB::Symbols::Test.sort{|x,y| x.strike <=> y.strike }.map(&:to_human).join("\n")
		<Option: IBM 20270115 put 75.0 SMART USD>
		<Option: IBM 20270115 put 80.0 SMART USD>
		<Option: IBM 20270115 put 85.0 SMART USD>
		<Option: IBM 20270115 put 90.0 SMART USD>
		<Option: IBM 20270115 put 95.0 SMART USD>
		<Option: IBM 20270115 put 100.0 SMART USD>
		<Option: IBM 20270115 put 105.0 SMART USD>
		<Option: IBM 20270115 put 110.0 SMART USD>
		<Option: IBM 20270115 put 115.0 SMART USD>
		<Option: IBM 20270115 put 120.0 SMART USD>
		<Option: IBM 20270115 put 125.0 SMART USD>
		<Option: IBM 20270115 put 130.0 SMART USD>
		<Option: IBM 20270115 put 135.0 SMART USD>
		<Option: IBM 20270115 put 140.0 SMART USD>
		<Option: IBM 20270115 put 145.0 SMART USD>
		<Option: IBM 20270115 put 150.0 SMART USD>
		<Option: IBM 20270115 put 155.0 SMART USD>
		<Option: IBM 20270115 put 160.0 SMART USD>
		<Option: IBM 20270115 put 165.0 SMART USD>
		<Option: IBM 20270115 put 170.0 SMART USD>
		<Option: IBM 20270115 put 175.0 SMART USD>
		<Option: IBM 20270115 put 180.0 SMART USD>
		<Option: IBM 20270115 put 185.0 SMART USD>
		<Option: IBM 20270115 put 190.0 SMART USD>
		<Option: IBM 20270115 put 195.0 SMART USD>
		<Option: IBM 20270115 put 200.0 SMART USD>
		<Option: IBM 20270115 put 210.0 SMART USD>
		<Option: IBM 20270115 put 220.0 SMART USD>
		<Option: IBM 20270115 put 230.0 SMART USD>

```
`size`, `first`, `map`, `find`, `find_all` and `sort` are provided by `Enumerable` and are applied to
the contracts, `[]` is provided by `IB::Symbols` and looks the contract up by its key. Note that the
keys are integers here, so `Test[100]` finds the option, `Test[100.0]` does not.
