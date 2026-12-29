---
title: Setup Ruby and Install the Software
tags: [getting_started, troubleshooting]
keywords: ruby, rvm, bundler, installation, gem
summary: "Ruby is installed with rvm; ib-api is then either installed as a gem or cloned into the workspace."
sidebar: ibruby_sidebar
permalink: Setup_Ruby_and_Install_the_Software.html
folder: ibruby
---

## Install Ruby with rvm

Ruby is not a mainstream language, and the version shipped with an operating system is usually too old or too tightly owned by the system package manager to be useful. [rvm](https://rvm.io) installs and maintains Ruby in user space, so no `sudo` is needed for any of the steps below.

`ib-api` requires **Ruby 3.0 or newer**; the current maintenance releases are 3.3 and up.

Install rvm itself. It verifies its releases, so import the signing keys first:

```
 $ gpg --recv-keys 409B6B1796C275462A1703113804BB82D39DC0E3 7D2BAF1CF37B13E2069D6956105BD0E739499BDB
 $ \curl -sSL https://get.rvm.io | bash -s stable
```

Log out and in again so the shell functions are loaded, then install a Ruby and make it the default:

```
 $ rvm install 3.3
 $ rvm use 3.3 --default
 $ ruby -v
   ruby 3.3.7 ...
```

On Debian and Ubuntu systems rvm is also available as an `apt` package; see the [ubuntu_rvm project page](https://github.com/rvm/ubuntu_rvm) for the two-line version of the above.

Finally install [Bundler](http://bundler.io/), which keeps a project's gem versions consistent:

```
 $ gem install bundler
```

{% include tip.html content="`rvm list` shows the installed Rubies, `rvm use 3.1` switches to another one for the current shell." %}

### macOS

The Ruby under `/usr/bin` belongs to the operating system and is not writable. Do not fight it with `sudo gem install`; install a Ruby of your own with rvm as described above, or with [Homebrew](https://brew.sh) (`brew install ruby`, then log out and in again). Either way, check afterwards that your own Ruby comes first:

```
 $ which ruby
   ~/.rvm/rubies/ruby-3.3.7/bin/ruby
 $ which gem
   ~/.rvm/rubies/ruby-3.3.7/bin/gem
```

## Install ib-api

Every machine that talks to the TWS needs a running TWS or Gateway. The gem connects to it over a socket; it does not start or configure it. See [Connect to the TWS](connect_to_tws.html) for the ports and the settings to check in the trading application.

### As a gem

```
 $ gem install ib-api
```

`ib-api` depends on `activesupport`, `activemodel`, `zeitwerk`, `workflow`, `terminal-table`, `ox` and `google-protobuf`. Precompiled versions of the protobuf gem exist for the common platforms. Where Bundler has to build it from source, a C++ toolchain and `cmake` are required (`build-essential` on Debian/Ubuntu, the Xcode command line tools on macOS).

### From the repository

To read the code, run the specs or work on the gem itself, install it into a workspace:

```
 $ mkdir ~/workspace && cd ~/workspace
 $ git clone https://github.com/ib-ruby/ib-api.git
 $ cd ib-api
 $ bundle install
```

The plugins live in `plugins/ib/`, the models in `models/ib/`, the message definitions in `lib/ib/`. With a TWS running locally, everything needed to explore the library is now in place -- see the [Interactive Console](console.html).

### In a project

Add the gem to the project's `Gemfile` and require it at the top of the script:

```ruby
# Gemfile
gem 'ib-api'
```

```ruby
require 'bundler/setup'
require 'ib-api'
```

`bundle install` in the project directory, then run the script. How to set up such a project from scratch is described in [Create a new Project](Create_a_new_project.html).

## Test the Installation

```ruby
require 'ib-api'

ib = IB::Connection.new          # localhost:4002, paper trading
ib.try_connection!
ib.ready?                        # => true
ib.server_version                # => 228
ib.disconnect!
```

If the last run raises `Errno::ECONNREFUSED`, nothing is listening on that port: the Gateway is not running, or it is configured for a different port.

 (Last update: December 26, 2026)
