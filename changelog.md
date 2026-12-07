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


