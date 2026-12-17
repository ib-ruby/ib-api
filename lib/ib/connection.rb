module IB
  # Encapsulates API connection to TWS or Gateway
  class Connection


  ## -------------------------------------------- Interface ---------------------------------
  ## public attributes: socket, next_local_id ( alias next_order_id)
  ## public methods:  connect (alias open), disconnect, connected?
  ##          subscribe, unsubscribe
  ##          send_message (alias dispatch)
  ##          place_order, modify_order, cancel_order
  ## public data-queue: received,  received?, wait_for, clear_received
  ## misc:        reader_running?

  include ::Support::Logging   # provides default_logger
  include  Plugins
  include Workflow

    mattr_accessor :current

    attr_accessor  :socket #   Socket to IB server (TWS or Gateway)
    attr_accessor  :next_local_id # Next valid order id
    attr_accessor  :client_id
    attr_accessor  :server_version
    attr_accessor  :client_version
    attr_accessor  :host
    attr_accessor  :received
    attr_accessor  :port
    attr_accessor  :plugins
    alias next_order_id next_local_id
    alias next_order_id= next_local_id=

    def workflow_state
      @workflow_state
    end

    workflow do
      state :virgin do
        event :try_connection,              transitions_to: :ready
        event :activate_managed_accounts,   transitions_to: :gateway_mode
        event :collect_data,                transitions_to: :lean_mode
      end

      state :lean_mode do
        event :try_connection,              transitions_to: :ready
      end

      state :gateway_mode do
        event :try_connection,              transitions_to: :ready
        event :initialize_managed_accounts, transitions_to: :account_based_operations
      end
      state :ready do
        event :initialize_managed_accounts, transitions_to: :account_based_operations  #  plugin managed_account
        event :disconnect,                  transitions_to: :disconnected
      end
      state :disconnected do
        event :try_connection,              transitions_to: :ready
        event :activate_managed_accounts,   transitions_to: :gateway_mode              #  plugin managed_account

      end

      state :account_based_operations do
        event :disconnect,                  transitions_to: :disconnected
        event :initialize_order_handling,   transitions_to: :account_based_orderflow   # plugin process-orders
      end

      state :account_based_orderflow do
        event :disconnect,                  transitions_to: :disconnected
      end

       on_transition do |_from, to, _triggering_event, *_event_args|
         logger.warn { "Workflow:: #{workflow_state} -> #{to}" }
       end
    end


    def initialize host: '127.0.0.1:4002',  # combination of host +  port
      port: nil,
      #:port => '7497', # TWS connection  --> demo          7496:  production
      # connect: true, # Connect at initialization                           ---> disabled in favour of Connection.new.try_connection!
      # received:  true, # Keep all received messages in a @received Hash    ---> disabled; automatically disabled in lean- and
      #                                                                                     gateway-modus
      logger: nil,
      client_id:  rand( 1001 .. 9999 ) ,
      client_version: IB::Messages::CLIENT_VERSION, # lib/ib/server_versions.rb
      optional_capacities: "", # TWS-Version 974: "+PACEAPI"
      plugins: [],
      #server_version: IB::Messages::SERVER_VERSION, # lib/messages.rb
      **any_other_parameters_which_are_ignored
    # V 974 release motes
    # API messages sent at a higher rate than 50/second can now be paced by TWS at the 50/second rate instead of potentially causing a disconnection. This is now done automatically by the RTD Server API and can be done with other API technologies by invoking SetConnectOptions("+PACEAPI") prior to eConnect.

      Connection.current = self
      self.class.configure_logger logger
      # enable specification of host and port through host: 'localhost:4002' as parameter
      host, port = (host+':'+port.to_s).split(':')
      # convert parameters into instance-variables and assign them
      method(__method__).parameters.each do |type, k|
        next unless type == :key  ##  available: key , keyrest
        next if k.to_s == 'logger'
        v = eval(k.to_s)
        instance_variable_set("@#{k}", v) unless v.nil?
      end

      # A couple of locks to avoid race conditions in JRuby
      @subscribe_lock = Mutex.new
      @receive_lock = Mutex.new
      @message_lock = Mutex.new

      @parser =  nil
      @connected = false

      @plugins.each do |name|
        activate_plugin name
      end

      @next_local_id = nil

      #
      # this block is executed before tws-communication is established
      # Its intended for globally available subscriptions of tws-messages
      yield self if block_given?

    end

    # read actual order_id and
    # connect if not connected
    def update_next_order_id
      q = Queue.new
      subscription = subscribe(:NextValidId) { |msg| q.push msg.local_id }
      try_connection! unless connected?
      send_message :RequestIds
      th = Thread.new { sleep 5; q.close }
      @next_local_id = q.pop
      if q.closed?
         error 'Could not get NextValidID', :reader
      else
        th.kill
      end
      unsubscribe subscription
      @next_local_id  # return next_id
    end

    ### Working with connection
    def connected?
      @connected
    end
    #
    ### Event  –  call through  Connection-object.try_connection!

  protected

    def try_connection
      logger.progname='IB::Connection#Event:TryConnection'
      if connected?
        error  "Already connected!"
        return
      end
      # TWS always sends NextValidId message at connect -subscribe save this id
      subscribe(:NextValidId) do |msg|
        logger.progname = "Connection"
        @next_local_id = msg.local_id
        logger.info { "Got next valid order id: #{@next_local_id}." }
      end

			retries = 360   # 1 h 
			begin
				self.socket = IB::Socket.open(@host, @port)
        socket.initialising_handshake
        @parser =  RawMessageParser.new socket
        @parser.each do | the_message |
  #      socket.decode_message( socket.receive_messages ) do  | the_message |
                  #puts "TheMessage :: #{the_message.inspect}" 
          @server_version =  the_message.shift.to_i.freeze
          error "ServerVersion does not match  #{@server_version} <--> #{MAX_CLIENT_VER}" if @server_version != MAX_CLIENT_VER

          @remote_connect_time = DateTime.parse the_message.shift.freeze
          @local_connect_time = Time.now.freeze
          @connected = true
          break  #  only receive one message
        end
			rescue Errno::ECONNRESET, Errno::ECONNREFUSED, Errno::EHOSTUNREACH => e
				if (retries -= 1) > 0
					logger.warn "Connection refused, retrying in 10 seconds (#{retries} retries left)..."
					sleep 10
					retry
				else
					logger.error "Connection failed after multiple retries: #{e.message}"
					raise
				end
      end

      # V100 initial handshake
      # Parameters borrowed from the python client
      start_api = 71
      version = 2
      #     optcap = @optional_capacities.empty? ? "" : " "+ @optional_capacities
      socket.send_messages start_api, version, @client_id  , @optional_capacities
      logger.fatal{ "Connected to server, version: #{@server_version}, " +
                 "using client-id: #{client_id},\n   connection time: " +
                 "#{@local_connect_time} local, " +
                 "#{@remote_connect_time} remote." }
      start_reader
    rescue IB::TransmissionError =>e
      logger.fatal "Transmission Error: Retrying establishing the connection"
      logger.fatal  e.msg
      disconnect!
       try_connection!
    #  update_next_order_id
    end


    ### Event  –  call through  Connection-object.disconnect!
    def disconnect
      if reader_running?
        @reader_running = false
        @reader_thread.join
      end
      socket.close
      @connected = false
    end


    public

    # disconnect and restart communication with the tws.
    #
    # cancels all subscriptions and reestablishes standard
    # subscriptions for the current workflow state.
    #
    # connects if called in the disconnected state
    #
    #
    # Usecase:
    # 3.2.0 :015 > Symbols::Stocks.msft.verify
    # A: Error reading request. Unable to parse data. java.lang.NumberFormatException: For input string: "MSFT"
    # 
    # ^C/usr/share/rvm/rubies/ruby-3.2.0/lib/ruby/3.2.0/irb.rb:438:in `raise': abort then interrupt! (IRB::Abort)
    #       from <internal:thread_sync>:18:in `pop'
    #       from /home/ubuntu/labor/ib-api/plugins/ib/verify.rb:164:in `_verify'
    #       from /home/ubuntu/labor/ib-api/plugins/ib/verify.rb:78:in `verify'
    #       from (irb):15:in `<main>'
    #       from ./console:96:in `<main>'
    # 3.2.0 :016 > C.reconnect
    #   F: Connected to server, version: 165, using client-id: 2000,
    #      connection time: 2024-11-21 20:57:57 +0100 local, 2024-11-21T19:57:57+00:00 remote.
    #   => 227896
    # 3.2.0 :017 > Symbols::Stocks.msft.verify
    #  => [<Stock: MSFT USD NASDAQ>]
    #
    def reconnect
      return if workflow_state == "virgin"
      old_workflowstate =  workflow_state.dup
      disconnect! unless disconnected?

      unsubscribe *@subscribers.map{|_,m| m.keys}.flatten.uniq

      if ["ready", "lean_mode", "disconnected"].include? old_workflowstate
        try_connection!
      else
        activate_managed_accounts!
        unless old_workflowstate == 'gateway_mode' 
          initialize_managed_accounts! 
          initialize_order_handling!   unless old_workflowstate != "account_based_orderflow"
        end
      end
    end


    ### Working with message subscribers

    # Subscribe Proc or block to specific type(s) of incoming message events.
    # Listener will be called later with received message instance as its argument.
    # Returns subscriber id to allow unsubscribing
    def subscribe *args, &block
      @subscribe_lock.synchronize do
        subscriber = args.last.respond_to?(:call) ? args.pop : block
        id = random_id

       error  "Need subscriber proc or block ", :args  unless subscriber.is_a? Proc

        args.each do |what|
          message_classes =
          case
          when what.is_a?(Class) && what < IB::Messages::Incoming::AbstractMessage
            [what]
          when what.is_a?(Symbol)
            if IB::Messages::Incoming.const_defined?(what)
              [IB::Messages::Incoming.const_get(what)]
    #        elsif TechnicalAnalysis::Signals.const_defined?(what)
    #          [TechnicalAnalysis::Signals.const_get?(what)]
            else
              error "#{what} is no IB::Messages class"
            end
          when what.is_a?(Regexp)
            Messages::Incoming::Classes.values.find_all { |klass| klass.to_s =~ what }
          else
            error  "#{what} must represent incoming IB message class"
          end
     # @subscribers_lock.synchronize do
          message_classes.flatten.each do |message_class|
            # TODO: Fix: RuntimeError: can't add a new key into hash during iteration
            subscribers[message_class][id] = subscriber
          end
     # end  # lock
        end

        id
      end
    end

    # Remove all subscribers with specific subscriber id
    def unsubscribe *ids
      @subscribe_lock.synchronize do
        ids.collect do |id|
          removed_at_id = subscribers.map { |_, subscribers| subscribers.delete id }.compact
          logger.error  "No subscribers with id #{id}"   if removed_at_id.empty?
          removed_at_id # return_value
        end.flatten
      end
    end


    ### Working with received messages Hash
    # Clear received messages Hash
    def clear_received *message_types
      @receive_lock.synchronize do
        if message_types.empty?
          received.each { |message_type, container| container.clear }
        else
          message_types.each { |message_type| received[message_type].clear }
        end
      end
    end



    # Hash of received messages, keyed by message type
    def received
      @received_hash ||= Hash.new do |hash, message_type|
        # enable access to the hash via
        # ib.received[:MessageType].attribute
        the_array = Array.new
        def the_array.method_missing(method, *key)
          unless method == :to_hash || method == :to_str #|| method == :to_int
            return self.map{|x| x.public_send(method, *key)}
          end
        end
      hash[message_type] = the_array
      end
    end

    # Check if messages of given type were received at_least n times
    def received? message_type, times=1
      @receive_lock.synchronize do
        received[message_type].size >= times
      end
    end


    # Wait for specific condition(s) - given as callable/block, or
    # message type(s) - given as Symbol or [Symbol, times] pair.
    # Timeout after given time or 1 second.
    # wait_for depends on Connection#received. If collection of messages through recieved
    # is turned off, wait_for loses most of its functionality

    def wait_for *args, &block
      timeout = args.find { |arg| arg.is_a? Numeric } # extract timeout from args
      end_time = Time.now + (timeout || 1) # default timeout 1 sec
      conditions = args.delete_if { |arg| arg.is_a? Numeric }.push(block).compact

      until end_time < Time.now || satisfied?(*conditions)
        if reader_running?
          sleep 0.05
        else
          process_messages
        end
      end
    end

    ### Working with Incoming messages from IB


    protected
    def reader_running?
      @reader_running && @reader_thread && @reader_thread.alive?
    end

    # Process incoming messages during *poll_time* (50) msecs, nonblocking
    def process_messages poll_time = 50 # in msec
      time_out = Time.now + poll_time/1000.0
      begin
      while (time_left = time_out - Time.now) > 0
        # If socket is readable, process single incoming message
  # windows environment: just read the socket
  if  RUBY_PLATFORM.match(/cygwin|mswin|mingw|bccwin|wince|emx/)
    process_message if select [socket], nil, nil, time_left
  else
  # the following  checks for shutdown of TWS side; ensures we don't run in a spin loop.
  # unfortunately, it raises Errors in windows environment
    if select [socket], nil, nil, time_left
      # Peek at the message from the socket; if it's blank or recvmsg returns nil
      # (Ruby 3.4+ behavior), the server side of connection (TWS) has likely shut down.
      peek_result = socket.recvmsg(100, ::Socket::MSG_PEEK)
      socket_likely_shutdown = peek_result.nil? || peek_result[0] == ""
      # We go ahead process messages regardless (a no-op if socket_likely_shutdown).
      process_message
      # After processing, if socket has shut down we sleep for 100ms
      # to avoid spinning in a tight loop. If the server side somehow
      # comes back up (gets reconnedted), normal processing
      # (without the 1s wait) should happen.
      sleep(1) if socket_likely_shutdown
    end  # if
  end    # if
      end      # while
      rescue Errno::ECONNRESET => e
        logger.fatal e.message
        if e.message =~ /Connection reset by peer/
          logger.fatal "Is another client listening on the same port?"
          error "try reconnecting with a different client-id", :reader
        else
          logger.fatal "Aborting"
          Kernel.exit
        end
      end
    end

    ### Sending Outgoing messages to IB

    # Send an outgoing message.
    # returns the used request_id if appropiate, otherwise "true"
    public
    def send_message what, *args
      message =
      case
      when what.is_a?(Messages::Outgoing::AbstractMessage)
        what
      when what.is_a?(Class) && what < Messages::Outgoing::AbstractMessage
        what.new *args
      when what.is_a?(Symbol)
        Messages::Outgoing.const_get(what).new *args
      else
       error "Only able to send outgoing IB messages"
      end
      error   "Not able to send messages, IB not connected!"  unless connected?
      begin
      @message_lock.synchronize do
      message.send_to socket
      end
      rescue Errno::EPIPE
        logger.error{ "Broken Pipe, trying to reconnect"  }
        reconnect
        retry
      end
      ## return the transmitted message
      message.data[:request_id].presence || true
    end

    alias dispatch send_message # Legacy alias

    # Place Order (convenience wrapper for send_message :PlaceOrder).
    # Assigns client_id and order_id fields to placed order. Returns assigned order_id.
    def place_order order, contract
     # order.place contract, self  ## old
      error "Unable to place order, next_local_id not known" unless @next_local_id
      error "local_id present. Order is already placed. Do might use modify insteed"  unless  order.local_id.nil?
      order.client_id = client_id
      order.local_id = @next_local_id
      @next_local_id += 1
      order.placed_at = Time.now
      modify_order order, contract
    end

    # Modify Order (convenience wrapper for send_message :PlaceOrder). Returns order_id.
    def modify_order order, contract
      error "Unable to modify order; local_id not specified" if order.local_id.nil?
      order.modified_at = Time.now
      # if con_id is present, to place an order  use only con_id and exchange
      send_message :PlaceOrder,
        :order => order.then{|y| y.contract =  nil; y},
        :contract => contract.con_id.to_i > 0 ?  Contract.new( con_id: contract.con_id, exchange: contract.exchange || 'SMART' ) : contract,
        :local_id => order.local_id
      order.local_id  # return value
    end

    # Cancel Orders by their local ids (convenience wrapper for send_message :CancelOrder).
    def cancel_order *local_ids
      local_ids.each do |local_id|
        send_message :CancelOrder, :local_id => local_id.to_i
      end
    end

    # Start reader thread that continuously reads messages from @socket in background.
    # If you don't start reader, you should manually poll @socket for messages
    # or use #process_messages(msec) API.
    protected
    def start_reader
      if @reader_running
        @reader_thread
      else # connected?  # if called from try_connection, the connected state is not set
        Thread.abort_on_exception = true
        @reader_running = true
        @reader_thread = Thread.new do
          begin
            process_messages while @reader_running
          rescue NoMethodError => e
            # this error is raised if the socket is closed (recvfrom returns nil)
            # a daily reset of the TWS is a typical reason for this
            if e.message.include?("undefined method '[]' for nil")
              logger.fatal "Socket read error. Connection likely closed by TWS. Reconnecting."
              @reader_running = false
              Thread.new{ reconnect }
            else
              # re-raise other NoMethodErrors
              raise e
            end
          rescue Errno::ECONNRESET => e
            logger.fatal "Connection reset. Reconnecting."
            logger.fatal e.message
            @reader_running = false
            Thread.new{ reconnect }
          end
        end
      end
    end

    # Message subscribers. Key is the message class to listen for.
    # Value is a Hash of subscriber Procs, keyed by their subscription id.
    # All subscriber Procs will be called with the message instance
    # as an argument when a message of that type is received.
    def subscribers
      @subscribers ||= Hash.new { |hash, subs| hash[subs] = Hash.new }
    end

    # Process single incoming message (blocking!)
    def process_message
      logger.progname='IB::Connection#process_message'

      ## decode mesage is included throught `prepare_data
#      socket.decode_message(  socket.receive_messages ) do | the_decoded_message |
      @parser.each do | the_decoded_message |
      # puts "THE deCODED MESSAGE #{ the_decoded_message.inspect}"
      msg_id = the_decoded_message.shift.to_i

        # Debug:
    #   logger.debug { "Got message #{msg_id} (#{Messages::Incoming::Classes[msg_id]})"}

        # Create new instance of the appropriate message type,
        # and have it read the message from socket.
        # NB: Failure here usually means unsupported message type received
         
      ## raising IB::TransmissionError if something went wrong.
      ## the calling program has to initiate reconnection
      logger.fatal { the_decoded_message } unless Messages::Incoming::Classes[msg_id]
        error "Got unsupported message #{msg_id}", :reader  unless Messages::Incoming::Classes[msg_id]
        error "Something strange happened - Reader has to be restarted" , :reader, true if msg_id.to_i.zero?
        begin
          msg = Messages::Incoming::Classes[msg_id].new(the_decoded_message)
        rescue Messages::Incoming::TickByTick::InvalidTimestamp
          warn_invalid_tick_timestamp
          next
        rescue IB::TransmissionError 
          logger.fatal { the_decoded_message } 
          raise
        end

        # Deliver message to all registered subscribers, alert if no subscribers
        # Ruby 2.0 and above: Hashes are ordered.
        # Thus first declared subscribers of a class are executed first
        @subscribe_lock.synchronize do
          subscribers[msg.class].each { |_, subscriber| subscriber.call(msg) }
        end
        logger.info { "No subscribers for message #{msg.class}!" } if subscribers[msg.class].empty?

        # Collect all received messages into a @received Hash
        if @received
          @receive_lock.synchronize do
            received[msg.message_type] << msg
          end
        end
      end
    end

    def warn_invalid_tick_timestamp
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return if @last_tick_warning && now - @last_tick_warning < 60

      @last_tick_warning = now
      logger.warn 'Skipping TickByTick with invalid timestamp'
    end

    def random_id
      rand 999999
    end

    # Check if all given conditions are satisfied
    def satisfied? *conditions
      !conditions.empty? &&
        conditions.inject(true) do |result, condition|
        result && if condition.is_a?(Symbol)
        received?(condition)
      elsif condition.is_a?(Array)
        received?(*condition)
      elsif condition.respond_to?(:call)
        condition.call
      else
        logger.error { "Unknown wait condition #{condition}" }
      end
    end
  end
end # class Connection
end # module IB
