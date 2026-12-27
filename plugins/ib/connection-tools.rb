module IB

=begin
Plugin for advanced Connections

Public API
==========

Extends IB::Connection

Provides
 * IB::Connection#check_connection
 * IB::Connection#try_connection with retry
 * IB::Connection#submit_to_alert_1102

=end

  module ConnectionTools
    # Handy method to ensure that a connection is established and active.
    #
    # The connection is reset on the IB-side at least once a day. Then the
    # IB-Ruby-Connection has to be reestablished, too.
    #
    # check_connection reconnects if necessary and returns nil if the connection is lost.
    #
    # Individial subscriptions have to be placed **after** checking the connection!
    #
    # The probe is a RequestCurrentTime, which TWS answers with a CurrentTime message.
    # As every attempt waits for timeout seconds, a dead connection is detected after
    # timeout * max_tries seconds at the latest.
    #
    #  a =  Time.now; IB::Connection.current.check_connection; b= Time.now ;b-a
    #   => 0.00066005
    #
    def check_connection timeout: 0.1, max_tries: 10
      result = nil
      subscription = subscribe(:CurrentTime) { |message| result = message }
      max_tries.times do
        begin
          send_message :RequestCurrentTime
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
          while result.nil? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
            reader_running? ? sleep(0.005) : process_messages(10)
          end
        rescue IB::Error, IB::ConnectionError, IB::TransmissionError, IOError, SystemCallError => e
          logger.info { "Connection lost: #{e} ... trying to reconnect" }
          unsubscribe subscription
          begin
            reconnect
          rescue Workflow::NoTransitionAllowed
            logger.warn{ "Reconnect is not possible, actual state: #{workflow_state} cannot be reached after disconnection"}
            raise
          end
          # reconnect clears all subscriptions, including the probe
          subscription = subscribe(:CurrentTime) { |message| result = message }
        end
        break if result
      end
      unsubscribe subscription
      result
    end

    # TWS announces the loss(1101) and the restore(2102) of its own connection to
    # the server. Reacting to them needs a reconnect, as the subscriptions are lost
    # with the connection.
    def submit_to_alert_1102
      subscribe( :Alert ) do | msg |
        next unless [1101, 2102].include? msg.code.to_i

        disconnect! unless disconnected?
        sleep 0.1
        check_connection
      end
    end
  end

  class Connection
    include ConnectionTools

    # The plugin contributes the retry loop only; establishing the connection stays
    # with the base implementation, which is kept here under its own name.
    alias_method :connect_once, :try_connection unless method_defined?(:connect_once)
    protected :connect_once

    # Up to 100 attempts: first 50 retries every 10 seconds, then every 60 seconds.
    # Subscriptions must be placed after this call returns.
    def try_connection maximal_count_of_retry=100
      i = -1
      begin
        connect_once
      rescue Errno::ECONNREFUSED
        i += 1
        if i < maximal_count_of_retry
          logger.info (i.zero? ? 'No TWS!' : "No TWS        Retry #{i}/ #{maximal_count_of_retry} ")
          sleep i < 50 ? 10 : 60
          retry
        else
          logger.info { "Giving up!!" }
          return false
        end
      rescue Errno::EHOSTUNREACH => e
        error "Cannot connect to specified host  #{e}", :reader, true
        return false
      rescue SocketError => e
        error 'Wrong Adress, connection not possible', :reader, true
        return false
      rescue IB::Error => e
        logger.info e
      end
      self
    end
    protected :try_connection
  end
end
