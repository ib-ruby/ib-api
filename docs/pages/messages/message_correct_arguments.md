---
title: List of Messages
tags: [message]
keywords: messages
last_updated: December 29, 2026
# summary: ""
sidebar: ibruby_sidebar
permalink: message_correct_arguments.html
folder: messages
---

An outgoing message is transmitted by `Connection#send_message`, which takes the message name and a single Hash:

```ruby
ib.send_message :RequestContractData, contract: IB::Symbols::Stocks.aapl
```

The keys of that Hash are the arguments of the message. They are written in snake_case; `lib/ib/protobuf/requests.rb` translates them into the camelCase fields of the protobuf request which goes on the wire. The arguments are close to those in the [official API documentation](https://interactivebrokers.github.io/tws-api/index.html#gsc.tab=0), but they are not identical, so it is worth knowing how to look them up.

Internally, a name is resolved in three steps:

1. `IB::Messages::Outgoing::RequestContractData.message_id` is looked up in `IB::Protobuf::MessageIds::OUTGOING`, which yields the internal name `:request_contract_data`.
2. `IB::Protobuf::ServerVersions::MINIMUMS` is checked against the server version. An older server refuses the message with an `IB::TransmissionError`.
3. `IB::Protobuf::Requests.fields(name, data)` builds the field Hash, and `Requests::CLASS_NAMES` names the protobuf class which is instantiated with it.

## Discovering the sendable messages

Two constants describe the set of messages which can actually be sent:

```ruby
> IB::Protobuf::MessageIds::OUTGOING.size
 => 85
> IB::Protobuf::Requests::CLASS_NAMES.size
 => 57
> IB::Protobuf::MessageIds::OUTGOING.keys & IB::Protobuf::Requests::CLASS_NAMES.keys
 => [:request_market_data, :cancel_market_data, :place_order, :cancel_order, :request_open_orders, ...]
```

`OUTGOING` lists every message-id the gem knows, `CLASS_NAMES` those which have a protobuf request class; every one of the 57 also has a branch in `Requests.fields`, so all of them can be sent. 52 of them additionally have a constant in `IB::Messages::Outgoing` -- exactly one per message -- and those are the names listed in the table below. The remaining five (`request_family_codes`, `cancel_pnl`, `cancel_pnl_single`, `cancel_contract_data`, `request_completed_orders`) have no constant and can only be addressed by their snake_case name.

To translate a message constant into the internal name:

```ruby
> IB::Protobuf::MessageIds::OUTGOING.key(IB::Messages::Outgoing::RequestMarketData.message_id)
 => :request_market_data
```

## Reading the arguments of one message

`Requests.fields` accepts exactly the same Hash which `send_message` takes. Calling it without a connection prints the accepted arguments: those which are read from `data` appear in the result.

```ruby
> IB::Protobuf::Requests.fields(:request_market_data,
      contract: IB::Symbols::Stocks.wfc, tick_list: [106, 107], snapshot: true)
 => {reqId: 7569,
     contract: <Protobuf::Contract: conId: 5110, symbol: "WFC", secType: "STK", exchange: "SMART", currency: "USD", comboLegs: []>,
     snapshot: true,
     regulatorySnapshot: false,
     marketDataOptions: {},
     genericTickList: "106,107"}
```

Omitted arguments either appear with their default (`regulatorySnapshot: false`) or are left out entirely, so compare two calls to find out how a message is filled.

<div class="bs-callout bs-callout-warning">
`IB::Messages::Outgoing::{Message}.properties?` is <strong>not</strong> the place to look. It reports the <em>data_map</em> of the message class, which is not kept in sync with the protobuf serializer.

<pre>
IB::Messages::Outgoing::RequestHistoricalData.properties?
 => [:request_id]     # 9 more arguments are accepted

IB::Messages::Outgoing::PlaceOrder.properties?
 => []                # local_id:, contract:, order: are required

IB::Messages::Outgoing::RequestCalculateImpliedVolatility.properties?
 => [..., :implied_volatility_options_count, :implied_volatility_options_conditions]
                       # the serializer reads implied_volatility_options:
</pre>
The classes in `IB::Messages::Outgoing` remain in the gem as containers for the message-ids; only `Requests.fields` describes the arguments.
</div>

## Messages which can be sent

`id` below stands for any of `request_id:`, `ticker_id:`, `id:`, `order_id:` or `local_id:`. Omit them and _IB-Ruby_ generates one, see [Request-ID](message_request_id.html). `PlaceOrder` and `CancelOrder` do not take part in that: they require `local_id:`.

| id  | Message | Arguments |
|-----|---------|-----------|
| 1   | `RequestMarketData` | `contract:`, `tick_list:`, `snapshot:`, `regulatory_snapshot:`, `mkt_data_options:` |
| 2   | `CancelMarketData` | id |
| 3   | `PlaceOrder` | `local_id:`, `contract:`, `order:` |
| 4   | `CancelOrder` | `local_id:` |
| 5   | `RequestOpenOrders` | none |
| 6   | `RequestAccountData` | `subscribe:` (true), `account_code:` |
| 7   | `RequestExecutions` | `client_id:`, `account:`, `time:`, `symbol:`, `sec_type:`, `exchange:`, `side:` |
| 8   | `RequestIds` | `number:` (1) |
| 9   | `RequestContractData` | `contract:`, id |
| 10  | `RequestMarketDepth` | `contract:`, `num_rows:`, `is_smart_depth:`, `mkt_data_options:` |
| 11  | `CancelMarketDepth` | id |
| 12  | `RequestNewsBulletins` | `all_messages:` |
| 13  | `CancelNewsBulletins` | none |
| 14  | `SetServerLoglevel` | `log_level:` |
| 15  | `RequestAutoOpenOrders` | `auto_bind:` |
| 16  | `RequestAllOpenOrders` | none |
| 17  | `RequestManagedAccounts` | none |
| 18  | `RequestFA` | `fa_data_type:` (1) |
| 19  | `ReplaceFA` | `fa_data_type:`, `xml:` |
| 20  | `RequestHistoricalData` | `contract:`, `end_date_time:`, `bar_size:`, `duration:`, `use_rth:`, `what_to_show:`, `format_date:` (2), `keep_up_to_date:`, `chart_options:` |
| 21  | `ExerciseOptions` | `contract:`, `exercise_action:`, `exercise_quantity:`, `account:`, `override:`, id |
| 22  | `RequestScannerSubscription` | `number_of_rows:`, `instrument:`, `location_code:`, `scan_code:`, `above_price:`, `below_price:`, `above_volume:`, `market_cap_above:`, `market_cap_below:`, `moody_rating_above:`, `moody_rating_below:`, `sp_rating_above:`, `sp_rating_below:`, `maturity_date_above:`, `maturity_date_below:`, `coupon_rate_above:`, `coupon_rate_below:`, `exclude_convertible:`, `average_option_volume_above:`, `scanner_setting_pairs:`, `stock_type_filter:`, `scanner_subscription_filter_options:`, `scanner_subscription_options:` |
| 23  | `CancelScannerSubscription` | id |
| 24  | `RequestScannerParameters` | none |
| 25  | `CancelHistoricalData` | id |
| 49  | `RequestCurrentTime` | none |
| 50  | `RequestRealTimeBars` | `contract:`, `bar_size:` (5), `what_to_show:`, `use_rth:`, `options:` |
| 51  | `CancelRealTimeBars` | id |
| 54  | `RequestCalculateImpliedVolatility` | `contract:`, `option_price:`, `under_price:`, `implied_volatility_options:` |
| 55  | `RequestCalculateOptionPrice` | `contract:`, `volatility:`, `under_price:`, `option_price_options:` |
| 56  | `CancelCalculateImpliedVolatility` | id |
| 57  | `CancelCalculateOptionPrice` | id |
| 58  | `RequestGlobalCancel` | none |
| 59  | `RequestMarketDataType` | `market_data_type:` |
| 61  | `RequestPositions` | none |
| 62  | `RequestAccountSummary` | `group:` ("All"), `tags:` |
| 63  | `CancelAccountSummary` | id |
| 64  | `CancelPositions` | none |
| 74  | `RequestPositionsMulti` | `account:` ("ALL"), `model_code:` |
| 75  | `CancelPositionsMulti` | id |
| 76  | `RequestAccountUpdatesMulti` | `account:` ("ALL"), `model_code:`, `ledger_and_nlv:` |
| 77  | `CancelAccountUpdatesMulti` | id |
| 78  | `RequestOptionChainDefinition` | `symbol:`, `exchange:`, `sec_type:`, `con_id:` |
| 82  | `RequestMarketDepthExchanges` | none |
| 84  | `RequestNewsArticle` | `provider_code:`, `article_id:`, `options:` |
| 85  | `RequestNewsProviders` | none |
| 86  | `RequestHistoricalNews` | `con_id:`, `provider_code:`, `start:`, `end_date_time:`, `total_results:`, `options:` |
| 87  | `RequestHeadTimeStamp` | `contract:`, `what_to_show:` ("Trades"), `use_rth:`, `format_date:` (2) |
| 88  | `RequestHistogramData` | `contract:`, `use_rth:`, `time_period:` |
| 89  | `CancelHistogramData` | id |
| 90  | `CancelHeadTimeStamp` | id |
| 98  | `CancelTickByTickData` | id |

Values in brackets are the defaults which `Requests.fields` applies. The minimum server version of every message is published in `IB::Protobuf::ServerVersions::MINIMUMS`, see [IB-Connection](connection.html).

Every message is registered under exactly one constant; the older alternative spellings (`RequestContractDetails`, `RequestAccountUpdates`, `RequestImpliedVolatility`, `ReqSecDefOptParams` and the like) are gone. The name of the protobuf request and the name of the constant need not agree -- `RequestOptionChainDefinition` is `:request_sec_def_opt_params` internally -- so translate with `OUTGOING.key( message_id )` as shown above.

## Messages which are not available

28 of the 85 message-ids have no branch in `Requests.fields`:

```
 52 request_fundamental_data       73 verify_and_auth_message        101 cancel_wsh_meta_data
 53 cancel_fundamental_data        79 request_soft_dollar_tiers      102 request_wsh_event_data
 65 verify_request                 81 request_matching_symbols       103 cancel_wsh_event_data
 66 verify_message                 83 request_smart_components       104 request_user_info
 67 query_display_groups           91 request_market_rule            105 request_current_time_in_millis
 68 subscribe_to_group_events      92 request_pnl                    107 cancel_historical_ticks
 69 update_display_group           94 request_pnl_single             108 request_config
 70 unsubscribe_from_group_events  96 request_historical_ticks       109 update_config
 71 start_api                      97 request_tick_by_tick_data
 72 verify_and_auth_request        100 request_wsh_meta_data
```

Only three of them have a constant in `IB::Messages::Outgoing` -- `RequestFundamentalData`, `CancelFundamentalData` and `RequestTickByTickData` -- for the others no class carries their id. Either way the answer is the same: `send_message` raises an `IB::TransmissionError` (`request_fundamental_data has no protobuf request serializer`). Fundamental data and tick-by-tick data are therefore not supported.

Five ids go the other way: 80 `request_family_codes`, 93 `cancel_pnl`, 95 `cancel_pnl_single`, 99 `request_completed_orders` and 106 `cancel_contract_data` are serialized and have a protobuf request class, but no constant addresses them. They are still sendable, as `send_message` accepts the snake_case name of `OUTGOING` next to the constant:

```ruby
ib.send_message :cancel_contract_data, request_id: 42
```

Both spellings work for every message; `ib.send_message :RequestMarketData, ...` and `ib.send_message :request_market_data, ...` are the same call.

One of the names above is transmitted by the gem itself: `StartApi` goes out immediately after the handshake. It is built as a protobuf object and handed to `Protobuf::Client#send`, which frames the message without consulting `Requests.fields`, so it never has to be sent by hand.

One of the names above is transmitted by the gem itself: `StartApi` goes out immediately after the handshake. It is built as a protobuf object and handed to `Protobuf::Client#send`, which frames the message without consulting `Requests.fields`, so it never has to be sent by hand.

{% include tip.html content= "Plugins wrap most of these messages in a friendlier API: [Market Price](market_price.html), [Historical Data](Historical_data.html), [Option-Chains](atm_options.html) and [Completed Orders](order_workflow.html#orders-which-left-the-book) send the requests and collect the answers for you." %}
