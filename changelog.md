Changelog
=============

| Date   |  Description |
|=++++   |=++++++++++++ |
| 30.8.2020 | migrating lib-files from ib-ruby-project |

| 28.11.2020| separating lib/model and lib/models to enable extension with
              ActiveRecord/Rails and OrientDB/ActiveOrient. |
|           | Introducing a Database-Switch in /lib/requires to omit 
              loading of model- and messages files. This has to be done 
							manually after assigning the database-model framework. |

| 1.12.2020 | moving model/ib/spread.rb from `ib-extensions` to `ib-api`.|
| 1.12.2020 | creating a dummy Contract#verify to guaranty safe operation of spreads |

|           | Preparation of a Gem-Release  |
| 23.2.2021 | Fixed retrieving of ContractDetail requests of Options with strikes < 1 
|           | Gem Release                   |

|  1.4.2024 | Proper monkey patching of classes through class_extensions (Prepare for Zeitwerk, V10)
|  2.4.2024 | Renaming of IBSupport and IBSocket to IB::Support and IB::Socket (Prepare for Zeitwerk, V10)
|  4.4.2024 | Apply Zeitwerk, V10
              Put `model` to the root directory (the files are then easily fetched through zeitwerk)
              Reorganizing Messages. One message class per file. Keeping general incoming and outgoing-files
|  1.1.2025 | introducing plugins 
|           | using a state machine to organize access to advanced featurs

|  7.5.2025 | Disabled verify buffer size to enable receiving historical datastreams
|           | Removed contract#verify! in favour of #contract.verify

|  5.6.2026 | Plugin order-store: keeps the orders of an account in a file database
| 15.6.2026 | Order#duplicate
|           | A socket error is logged, it does not end the connection any more
| 27.11.2026 | Singapore Dollar added to the list of predefined forex contracts
|  7.12.2026 | Plugin currency-close: swaps the balance of a currency into the base
|           | currency of the account. The currency hierarchy decides which way TWS
|           | quotes the pair; the balance of the second leg goes into cash_qty, the
|           | one of the first leg into total_quantity
|           | advanced-account: alert 399 announces a live order, it is neither the
|           | answer to the transmission nor a rejection. Pushing the openOrder echo
|           | into an already closed queue raised ClosedQueueError in the reader
|           | thread and ended the connection (Thread.abort_on_exception)
|           | Future#to_human shows the multiplier: contracts of one symbol but of
|           | different size (DAX and mini DAX, ESTX50 and mini ESTX50) printed the
|           | same string
|           | Bump to version 10.33.5

| 27.12.2026 | **Protobuf transport.** The socket talks the protobuf protocol of the
              IB-API: 4-byte length + 4-byte message-id + protobuf payload. The 200
              generated message-classes live in `lib/ib/protobuf/messages`, the
              id-tables in `lib/ib/protobuf/message_ids.rb`.
|           | The text protocol is removed. `Protobuf::Frame.decode` refuses a server
              version below 201, so a Gateway/TWS which does not speak protobuf is
              rejected at the handshake instead of silently misinterpreted.
|           | Incoming frames are decoded and adapted into the known
              `IB::Messages::Incoming` classes, thus `subscribe`, `wait_for` and the
              `received`-buffer keep their behaviour. The buffer is opt-in now:
              `IB::Connection.new received: true` (or `ib.received = true`).
|           | 56 outgoing requests have protobuf serializers; a request which is not
              wired yet raises `IB::TransmissionError` and can be sent through
              `IB::Protobuf::Client#send` directly.
|           | Connection#send_message, #place_order, #modify_order, #cancel_order are
              the only transmission primitives. The order-flow plugin is deleted - its
              `#place`/`#modify` duplicated Connection and were dead. The account-centric
              verbs are Advanced#add (`place`) and Advanced#close, both taking the
              what-if-gate `margin:`; `Order#check_margin` is replaced by
              `preview(order:, contract:).order_state.forecast`.
|           | Plugin alerts: single entry point `alerts`, the responses are defined in
              `plugins/ib/alerts/{base,gateway,order}-alerts.rb`
|           | ScannerData announces the end of a scan by an own message, the whole
              result-set is carried by the ScannerData message itself.
|           | Orders which are recycled from a TWS-answer carry `transmit == false` and
              have to be set to true before re-transmission.
|           | Version 1054.1 - the version number names the API-release whose protobuf
              definitions are shipped

| 29.12.2026 | **Protobuf order and condition fixes.** Corrected condition conjunction and
              execution-condition fields, preserved algo and pegged/scale order
              fields, and fixed volatility types and fractional condition values.
|           | Added option-chain selection fixes and paper-only integration coverage for
              order types, algo strategies, conditions, and execution decoding.

| 29.12.2026 | **Completed orders.** `Connection#request_completed_orders` (message-id 99,
              server version 204) asks the server for the orders which left the book and
              returns them as `IB::Order`s with their contracts and their final order
              states. They are not added to `Account#orders` - they are not actionable
              and `locate_order` would not find them. The request builders stand at 57
              of the 85 outgoing ids.
|           | `CompletedOrder` answers `order`, `contract` and `order_state` as
              `OpenOrder` does and adds `completed_status` and `completed_time`;
              `CompletedOrdersEnd` closes the list. The request has no constant in
              `IB::Messages::Outgoing`, so by hand it takes the snake_case name.
|           | The documentation moved from the ib-doc repository into `docs/` of this
              one. It is built by GitHub Actions and published at
              https://ib-ruby.github.io/ib-api/


