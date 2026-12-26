
require "zeitwerk"
require "active_model"
require 'active_support/concern'
require 'active_support/core_ext/module/attribute_accessors.rb'
require 'bigdecimal/util'   # provides .to_d  for numeric and string classes
require 'class_extensions'
require 'logger'
require 'terminal-table'
require 'workflow'

#require 'ib/version'
#require 'ib/connection'

require "server_versions"

require 'ib/constants'
require 'ib/errors'
#loader =  Zeitwerk::Loader.new
loader =  Zeitwerk::Loader.for_gem(warn_on_extra_files: false)
loader.ignore("#{__dir__}/server_versions.rb")
loader.ignore("#{__dir__}/ib-api.rb")
loader.ignore("#{__dir__}/ib/contract.rb")
loader.ignore("#{__dir__}/ib/constants.rb")
loader.ignore("#{__dir__}/ib/errors.rb")
loader.ignore("#{__dir__}/ib/order_condition.rb")
loader.ignore("#{__dir__}/ib/messages/outgoing/old-place-order.rb")
loader.ignore("#{__dir__}/ib/messages/outgoing/new-place-order.rb")
loader.ignore("#{__dir__}/ib/protobuf.rb")
loader.ignore("#{__dir__}/ib/protobuf/messages.rb")
loader.ignore("#{__dir__}/ib/protobuf/message_ids.rb")
loader.ignore("#{__dir__}/ib/protobuf/message_adapter.rb")
loader.ignore("#{__dir__}/ib/protobuf/requests.rb")
loader.ignore("#{__dir__}/ib/protobuf/messages")
#loader.ignore("#{__dir__}/models")
loader.inflector.inflect(
                         "ib" => "IB",
                         "receive_fa" => "ReceiveFA",
                         "tick_efp" => "TickEFP",
                        )
#loader.push_dir("#{__dir__}")
loader.push_dir("#{__dir__}/../models/")
loader.push_dir("#{__dir__}/../conditions/")
loader.setup
loader.eager_load
#require 'requires'
require 'ib/contract.rb'
require 'ib/order_condition.rb'
require 'ib/protobuf'
#IbRuby = Ib
#IB = Ib
