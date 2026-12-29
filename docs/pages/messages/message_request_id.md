---
title: Usage of Request_ID
tags: [message]
keywords: messages
last_updated: December 27, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: message_request_id.html
folder: messages
---

Most requests are answered by a stream of messages which belong together. To tell parallel requests apart, the request carries an id. _IB-Ruby_ accepts any of the names which the API uses for it:

```
:request_id  :ticker_id  :id  :order_id  :local_id
```

They are checked in that order by `IB::Protobuf::Requests.id`. When none of them is given, an id is generated, so the specification can always be omitted.

```ruby
ib = IB::Connection.new(host: 'localhost', port: 7497)
ib.subscribe(:ContractData) { |m| puts m.contract.as_table }
ib.subscribe(:ContractDataEnd) { |m| puts "finished with request-id: #{m.request_id}" }

ib.activate_plugin 'symbols'
ib.try_connection!
ib.send_message :RequestContractData, contract: IB::Symbols::Stocks.aapl
 => 171
 ┌───────┬────────┬────────┬──────────┬────────┬────────────┬───────────────┬───────┬────────┬──────────┐
 │       │ symbol │ con_id │ exchange │ expiry │ multiplier │ trading-class │ right │ strike │ currency │
 ╞═══════╪════════╪════════╪══════════╪════════╪════════════╪═══════════════╪═══════╪════════╪══════════╡
 │ Stock │ AAPL   │ 265598 │  SMART   │        │            │      NMS      │       │        │   USD    │
 └───────┴────────┴────────┴──────────┴────────┴────────────┴───────────────┴───────┴────────┴──────────┘
  finished with request-id: 171
```

`send_message` returns the id which was transmitted: the `reqId` of the request, or its `orderId`, or `true` for messages which carry neither. Specifying an id overrides the generated one.

```ruby
> IB::Protobuf::Requests.id(request_id: 1, ticker_id: 2, id: 3, order_id: 4, local_id: 5)
 => 1
> IB::Protobuf::Requests.id(local_id: 77)
 => 77
> IB::Protobuf::Requests.id({})
 => 4217                # rand(9_999)
```

Requests which address an order do not take part in this mechanism: `PlaceOrder` and `CancelOrder` require `local_id:`, which is the order-id assigned by `Connection#place_order` from `next_local_id`, the value announced by the `NextValidId` message. See [Placing Orders](order_placement.html).

## Messages using the request-id

Every request which is answered asynchronously takes one of the keys above:

```
RequestMarketData                 CancelHistoricalData              RequestAccountUpdatesMulti
CancelMarketData                  RequestRealTimeBars               CancelAccountUpdatesMulti
RequestExecutions                 CancelRealTimeBars                RequestOptionChainDefinition
RequestContractData               RequestCalculateImpliedVolatility RequestNewsArticle
RequestMarketDepth                RequestCalculateOptionPrice       RequestHistoricalNews
CancelMarketDepth                 CancelCalculateImpliedVolatility  RequestHeadTimeStamp
ReplaceFA                         CancelCalculateOptionPrice        RequestHistogramData
RequestHistoricalData             RequestAccountSummary             CancelHistogramData
ExerciseOptions                   CancelAccountSummary              CancelHeadTimeStamp
RequestScannerSubscription        RequestPositionsMulti             CancelTickByTickData
CancelScannerSubscription         CancelPositionsMulti
```

These messages take no id at all: `RequestOpenOrders`, `RequestAllOpenOrders`, `RequestManagedAccounts`, `RequestNewsBulletins`, `CancelNewsBulletins`, `RequestCurrentTime`, `RequestPositions`, `CancelPositions`, `RequestScannerParameters`, `RequestNewsProviders`, `RequestMarketDepthExchanges`, `RequestAutoOpenOrders`, `RequestGlobalCancel`, `RequestMarketDataType`, `RequestFA`, `SetServerLoglevel`, `RequestAccountData`. `RequestIds` is the exception: it takes `number:` instead.

{% include note.html content= "Generated ids are drawn from `rand(9_999)`. When several requests of the same type are running in parallel, pass an explicit `request_id:` to be sure the answers can be told apart." %}

## Examples using this feature

* [contract details](https://github.com/ib-ruby/ib-examples/blob/main/contract/contract_details)
* [historic data](https://github.com/ib-ruby/ib-examples/blob/main/contract/historic-data)
* [option data](https://github.com/ib-ruby/ib-examples/blob/main/contract/option_data)
* [option-greeks](https://github.com/ib-ruby/ib-examples/blob/main/contract/option-greeks)

{% include tip.html content= "The full argument list of every message is documented in [List of Messages](message_correct_arguments.html)." %}
