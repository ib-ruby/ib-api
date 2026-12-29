---
title: Create a new Project
tags: [getting_started]
keywords: project, gemfile, bundler, ib-examples, console
last_updated: December 26, 2026
summary: "A minimal project layout that has access to ib-api."
sidebar: ibruby_sidebar
permalink: Create_a_new_project.html
folder: ibruby
---

`ib-api` is an ordinary Ruby gem, so a project is a directory with a `Gemfile`.

## The Project Skeleton

```
 $ mkdir ~/workspace/trading_project && cd ~/workspace/trading_project
 $ git init                                  # version control
 $ bundle init                               # creates the Gemfile
```

Add the gem to the generated `Gemfile`:

```ruby
source 'https://rubygems.org'

gem 'ib-api'
```

and resolve it:

```
 $ bundle install
```

Every script can now use the library:

```ruby
require 'bundler/setup'
require 'ib-api'

ib = IB::Connection.new host: 'localhost:4002'
ib.activate_plugin :verify, :market_price
ib.try_connection!

puts IB::Stock.new( symbol: 'TAP' ).verify.first.to_human
```

Run it through Bundler, so that the versions of the `Gemfile.lock` are the ones actually loaded:

```
 $ bundle exec ruby my_script.rb
```

## Keeping the Configuration Out of the Code

Scripts tend to connect to different things during development. A small YAML file keeps that out of the source:

```yaml
# config.yml
:gateway: "127.0.0.1:4002"
:tws:     "localhost:7496"
:account: "DU167348"
:client_id: 2000
```

```ruby
require 'yaml'

config = YAML.load_file 'config.yml'
ib = IB::Connection.new host: config[:gateway], client_id: config[:client_id]
```

The gem reads no configuration file of its own; the connection parameters are whatever you pass to `IB::Connection.new`.

## A Local Console

The gem ships a preconfigured IRB session in its `bin/` directory. Copying that directory into a project gives the project the same playground, including the `console.yml` where the default ports and the client id live.

```
 $ cd ~/workspace/trading_project
 $ ib_gem=`bundle info --path ib-api`
 $ cp -r $ib_gem/bin .
 $ ./bin/console
```

Details in the [Interactive Console](console.html).

## Examples

The [ib-examples](https://github.com/ib-ruby/ib-examples) repository collects runnable scripts -- contract queries, option chains, account reports, notebook setups. They are written against the same API this documentation describes, so treat them as a starting point rather than as a framework to build on.

 (Last update: December 26, 2026)
