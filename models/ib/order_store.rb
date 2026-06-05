module IB
  class OrderStore
    class << self
      attr_accessor :base_dir

      def store(order, commission_report)
        return unless order && order.contract && order.account
        return unless commission_report&.commission

        path = File.join(base_dir || 'clients', "#{order.account}.orders")
        entry = build_entry(order, commission_report)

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
end
