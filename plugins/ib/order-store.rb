module IB
=begin

Plugin: order-store

Persist executed orders to a file-based database.

Public API
==========

Extends IB::Connection

* initialize_order_store

  subscribes to CommissionReport messages and persists executed orders
  to `clients/{account-id}.orders` (configurable via base_dir).

* base_dir

  Class-level accessor to configure where order files are stored.
  Defaults to the 'clients' directory.

Usage
=====
  ib.activate_plugin :process_orders, :order_store

  IB::OrderStore.base_dir = '/path/to/orders'  # optional

Note: The :order_store plugin auto-activates :process_orders for order
tracking and account_data access.

=end

  class OrderStore
    class << self
      attr_accessor :base_dir

      def store(order, commission_report)
        return unless order && order.contract && order.account
        return unless commission_report&.commission

        path = File.join(base_dir || 'clients', "#{order.account}.orders")
        entry = build_entry(order, commission_report)

        Dir.mkdir(File.dirname(path)) unless Dir.exist?(File.dirname(path))

        if File.exist?(path)
          File.write(path, entry + "\n", mode: 'a')
        else
          header = "# order_id | con_id | contract | strategy | order | commission | timestamp"
          File.write(path, "#{header}\n#{entry}\n")
        end
      end

      def build_entry(order, cr)
        contract = order.contract
        strategy = order.algo_strategy.presence || 'manual'
        "[#{order.local_id}] | #{contract.con_id} | #{contract.to_human[1..-2]} | #{strategy} | #{order.to_human[1..-60]} | #{cr.commission.to_s} | #{Time.now.to_s}"
      end
    end
  end

  module OrderStorePlugin
    def initialize_order_store!
      subscribe :CommissionReport do |msg|
        logger.info "CommissionReport -------#{msg.exec_id} :...:C: #{msg.commission} :...:P/L: #{msg.realized_pnl}-"

        order = nil
        account_data do |a|
          a.orders.each do |o|
            if o.executions.any? { |e| e.exec_id == msg.exec_id }
              order = o
              break
            end
          end
        end
        OrderStore.store(order, msg) if order
      end
    end
  end
end

class IB::Connection
  include IB::OrderStorePlugin
end

IB::Connection.current.activate_plugin 'process-orders'
IB::Connection.current.initialize_order_store!
