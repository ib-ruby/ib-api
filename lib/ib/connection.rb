module IB
  class Connection
    include ::Support::Logging
    include Plugins
    include Workflow

    mattr_accessor :current

    # headroom for the monotonic request-id counter
    REQUEST_ID_BASE = 100_000

    attr_accessor :socket, :next_local_id, :client_id, :server_version,
                  :client_version, :host, :port, :plugins
    alias next_order_id next_local_id
    alias next_order_id= next_local_id=

    def workflow_state
      @workflow_state
    end

    workflow do
      state :virgin do
        event :try_connection, transitions_to: :ready
        event :activate_managed_accounts, transitions_to: :gateway_mode
        event :collect_data, transitions_to: :lean_mode
      end
      state :lean_mode do
        event :try_connection, transitions_to: :ready
      end
      state :gateway_mode do
        event :try_connection, transitions_to: :ready
        event :initialize_managed_accounts, transitions_to: :account_based_operations
      end
      state :ready do
        event :initialize_managed_accounts, transitions_to: :account_based_operations
        event :disconnect, transitions_to: :disconnected
      end
      state :disconnected do
        event :try_connection, transitions_to: :ready
        event :activate_managed_accounts, transitions_to: :gateway_mode
      end
      state :account_based_operations do
        event :disconnect, transitions_to: :disconnected
        event :initialize_order_handling, transitions_to: :account_based_orderflow
      end
      state :account_based_orderflow do
        event :disconnect, transitions_to: :disconnected
      end
      on_transition { |_from, to, _event, *_args| logger.warn { "Workflow:: #{workflow_state} -> #{to}" } }
    end

    def initialize(host: "127.0.0.1:4002", port: nil, logger: nil,
                   client_id: rand(1001..9999), client_version: IB::Messages::CLIENT_VERSION,
                   optional_capacities: "", received: false, plugins: [], **_ignored)
      Connection.current = self
      self.class.configure_logger logger
      host, port = (host + ":" + port.to_s).split(":")
      @host = host
      @port = port.to_i
      @client_id = client_id
      @client_version = client_version
      @optional_capacities = optional_capacities
      @keep_received = received
      @plugins = plugins
      @connected = false
      @received = Hash.new { |hash, key| hash[key] = [] }
      @subscribe_lock = Mutex.new
      @receive_lock = Mutex.new
      @message_lock = Mutex.new
      @next_local_id = nil
      @plugins.each { |name| activate_plugin name }
      yield self if block_given?
    end

    def connected?
      @connected
    end

    def update_next_order_id
      return @next_local_id if @next_local_id

      try_connection! unless connected?
      queue = Queue.new
      subscription = @protobuf_client.subscribe(:next_valid_id) { |message| queue << message.orderId }
      @protobuf_client.request_ids(1)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
      while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline && queue.empty?
        process_messages(50) unless reader_running?
        sleep 0.01 if reader_running?
      end
      @next_local_id = queue.pop unless queue.empty?
      error "Could not get NextValidID", :reader unless @next_local_id
      @next_local_id
    ensure
      @protobuf_client.unsubscribe(subscription) if subscription
    end

    # Requests which are answered by ticks must not repeat an id, otherwise the response
    # of an older request is handed to the newer one.
    def next_request_id
      @request_id_lock ||= Mutex.new
      @request_id_lock.synchronize do
        @next_request_id = (@next_request_id || REQUEST_ID_BASE) + 1
      end
    end

    def subscribe(*args, &block)
      @subscribe_lock.synchronize do
        subscriber = args.last.respond_to?(:call) ? args.pop : block
        id = random_id
        error "Need subscriber proc or block", :args unless subscriber.is_a?(Proc)

        args.each do |what|
          message_classes = if what.is_a?(Class) && what < IB::Messages::Incoming::AbstractMessage
                              [what]
                            elsif what.is_a?(Symbol) && IB::Messages::Incoming.const_defined?(what)
                              [IB::Messages::Incoming.const_get(what)]
                            elsif what.is_a?(Regexp)
                              Messages::Incoming::Classes.values.find_all { |klass| klass.to_s.match?(what) }
                            else
                              error "#{what} is no IB::Messages class"
                            end
          message_classes.flatten.each { |message_class| subscribers[message_class][id] = subscriber }
        end
        id
      end
    end

    def unsubscribe(*ids)
      @subscribe_lock.synchronize do
        ids.flatten.map do |id|
          subscribers.flat_map { |_, entries| entries.delete(id) }.compact
        end.flatten
      end
    end

    def received
      @received
    end

    def received=(value)
      @keep_received = value
      @received = Hash.new { |hash, key| hash[key] = [] } if value
    end

    def received? message_type, times = 1
      @receive_lock.synchronize { received[message_type].size >= times }
    end

    def clear_received(*message_types)
      @receive_lock.synchronize do
        if message_types.empty?
          received.each_value(&:clear)
        else
          message_types.each { |message_type| received[message_type].clear }
        end
      end
    end

    def wait_for(*args, &block)
      timeout = args.find { |arg| arg.is_a?(Numeric) }
      end_time = Process.clock_gettime(Process::CLOCK_MONOTONIC) + (timeout || 1)
      conditions = args.reject { |arg| arg.is_a?(Numeric) }.push(block).compact
      until Process.clock_gettime(Process::CLOCK_MONOTONIC) >= end_time || satisfied?(*conditions)
        reader_running? ? sleep(0.05) : process_messages
      end
      satisfied?(*conditions)
    end

    def send_message what, *args
      error "Not able to send messages, IB not connected!" unless connected?
      name = outgoing_message_name(what)
      data = message_data(args.first, what)
      raise IB::TransmissionError, "#{what} has no protobuf message id" if name.nil?
      unless IB::Protobuf::ServerVersions.protobuf?(name, @server_version)
        minimum = IB::Protobuf::ServerVersions::MINIMUMS[name]
        raise IB::TransmissionError, (minimum ? "#{what} requires protobuf server version #{minimum}" : "#{what} is not supported by the protobuf API")
      end
      request = IB::Protobuf::Requests.build(name, data)
      request_id = request.reqId if request.respond_to?(:reqId)
      order_id = request.orderId if request.respond_to?(:orderId)
      @message_lock.synchronize { @protobuf_client.send(name, request) }
      request_id || order_id || data[:request_id] || data[:ticker_id] || data[:id] || data[:local_id] || true
    rescue Errno::EPIPE
      logger.error { "Broken Pipe, trying to reconnect" }
      reconnect
      retry
    end
    alias dispatch send_message

    def place_order order, contract
      error "Unable to place order, next_local_id not known" unless @next_local_id
      error "local_id present. Order is already placed, use modify_order instead" unless order.local_id.nil?
      order.client_id = client_id
      order.local_id = @next_local_id
      @next_local_id += 1
      order.placed_at = Time.now
      modify_order order, contract
    end

    def modify_order order, contract
      error "Unable to modify order; local_id not specified" if order.local_id.nil?
      order.modified_at = Time.now
      send_message :PlaceOrder,
        order: order.then { |value| value.contract = nil; value },
        contract: contract.con_id.to_i > 0 ? Contract.new(con_id: contract.con_id, exchange: contract.exchange || "SMART") : contract,
        local_id: order.local_id
      order.local_id
    end

    def cancel_order *local_ids
      local_ids.each { |local_id| send_message :CancelOrder, local_id: local_id.to_i }
    end

    def reconnect
      return if workflow_state == "virgin"

      old_workflowstate = workflow_state.dup
      disconnect! unless disconnected?
      unsubscribe(*subscribers.flat_map { |_, entries| entries.keys })
      if %w[ready lean_mode disconnected].include?(old_workflowstate)
        try_connection!
      else
        activate_managed_accounts!
        unless old_workflowstate == "gateway_mode"
          initialize_managed_accounts!
          initialize_order_handling! unless old_workflowstate == "account_based_orderflow"
        end
      end
    end

    protected

    def try_connection
      logger.progname = "IB::Connection#Event:TryConnection"
      return if connected?

      @protobuf_client = IB::Protobuf::Client.new(
        host: @host, port: @port, client_id: @client_id
      )
      self.socket = @protobuf_client.instance_variable_get(:@socket)
      @server_version = @protobuf_client.server_version
      @connected = true
      @local_connect_time = Time.now
      @protobuf_client.subscribe(:next_valid_id) do |message|
        @next_local_id = message.orderId
        logger.info { "Got next valid order id: #{@next_local_id}." }
      end
      logger.fatal { "Connected to server, version: #{@server_version}, using client-id: #{@client_id}" }
      start_reader
    rescue IB::TransmissionError => e
      logger.fatal "Transmission Error: Retrying establishing the connection"
      logger.fatal e.message
      disconnect! if connected?
      try_connection!
    end

    def disconnect
      @reader_running = false
      @reader_thread&.join(2)
      @protobuf_client&.close
      @connected = false
    end

    def start_reader
      return @reader_thread if reader_running?

      @reader_running = true
      @reader_thread = Thread.new do
        process_messages while @reader_running
      rescue IOError, Errno::ECONNRESET, Errno::EBADF
        @reader_running = false
      end
    end

    def reader_running?
      @reader_running && @reader_thread&.alive?
    end

    def process_messages poll_time = 50
      deliver_messages(@protobuf_client.poll(timeout: poll_time / 1000.0))
    end

    def deliver_messages(frames)
      Array(frames).each do |frame|
        next unless frame.protobuf

        message = IB::Protobuf::Decoder.decode(frame)
        msg = IB::Protobuf::MessageAdapter.wrap(frame.message_id, message)
        @next_local_id = msg.local_id if frame.message_id == 9
        deliver msg
        # ScannerData carries the whole result set, so the end of the scan is announced here
        deliver(Messages::Incoming::ScannerDataEnd.new(request_id: msg.request_id)) if frame.message_id == Messages::Incoming::ScannerData.message_id
      end
    end

    def deliver(msg)
      @subscribe_lock.synchronize do
        subscribers[msg.class].each_value { |subscriber| subscriber.call(msg) }
      end
      @receive_lock.synchronize { received[msg.message_type] << msg } if @keep_received
    end

    def subscribers
      @subscribers ||= Hash.new { |hash, key| hash[key] = {} }
    end

    def outgoing_message_name(what)
      return what.to_sym if what.is_a?(Symbol) && IB::Protobuf::MessageIds::OUTGOING.key?(what.to_sym)
      klass = what.is_a?(Class) ? what : (what.respond_to?(:message_id) ? what.class : Messages::Outgoing.const_get(what))
      IB::Protobuf::MessageIds::OUTGOING.key(klass.message_id)
    end

    # a message instance carries its own attributes
    def message_data(argument, what)
      source = argument.nil? ? what : argument
      return source.transform_keys(&:to_sym) if source.is_a?(Hash)
      return source.data.transform_keys(&:to_sym) if source.respond_to?(:data)
      {}
    end

    def random_id
      rand(999_999)
    end

    def satisfied?(*conditions)
      return false if conditions.empty?

      conditions.all? do |condition|
        case condition
        when Symbol then received?(condition)
        when Array then received?(*condition)
        else condition.call
        end
      end
    end
  end
end
