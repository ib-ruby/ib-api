---
title: Introduction
tags: [getting_started]
keywords: introduction, history, philosophy, ib-ruby
last_updated: December 26, 2026
summary: "What the project is and how it is built."
sidebar: ibruby_sidebar
permalink: ibruby_introduction.html
folder: ibruby
---

### Introduction by Paul Legato, the founder of the project

> This is a pure Ruby implementation of the Interactive Brokers API. It is not a wrapper for a Java or C++ API, but rather uses the socket API directly. So it does not have any dependencies other than TWS/Gateway itself.
>
> Why Ruby? Many people are put off by the amount of boilerplate code and plumbing required by the Java, ActiveX or C++ API to do even the simplest of things, like getting account data and placing or monitoring orders. This library intends to keep all the fluff away and let you focus on writing your business logic rather than useless boilerplate.
>
> No more endless definitions of obligatory methods you would never need, no spaghetti code dividing your execution flow between multiple callbacks and interfaces.
>
> Instead, a very simple paradigm is offered: your code interacts with the server (TWS or Gateway) through an exchange of messages. You subscribe to the server messages you are interested in and send the messages that request specific data. You wait for specific messages, or for other conditions you define. The execution flow stays under your control instead of being delegated somewhere.
>
> With this paradigm you can put together an automation of a daily TWS routine in a couple of minutes. Or you can build a mechanical trading system with complex order processing in a tenth of the code, and far more maintainable, than other API implementations allow. The choice is yours.

## The Project Today

That paradigm has not changed since 2008, when the first version was published. What the library exchanges over that socket has: current releases speak the protobuf protocol of the current TWS/Gateway API and use `google-protobuf` as their only protocol-level dependency. There is still no Java, C++ or .NET bridge involved, and there is still one object in the middle of everything: [`IB::Connection`](connection.html).

The gem is called **ib-api**. Everything beyond connecting and exchanging messages is a [plugin](ibruby_plugins.html) -- contract verification, market data, historical bars, option chains, account data, order handling. A script activates the plugins it needs and nothing else, and this site documents both levels.

The components are used in production and the repository is under active development.

| | |
| --- | --- |
| Source | [github.com/ib-ruby/ib-api](https://github.com/ib-ruby/ib-api) |
| Examples | [github.com/ib-ruby/ib-examples](https://github.com/ib-ruby/ib-examples) |
| Ruby | 3.0 or newer |
| Protocol | Interactive Brokers protobuf API, server version 201 and up |

To get started, see [Setup & Install](Setup_Ruby_and_Install_the_Software.html).

{% include links.html %}
