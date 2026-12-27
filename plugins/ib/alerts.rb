module IB
=begin

Plugin to define responses to the Alert messages of the tws-server

Public API
==========

IB::Alert.alert_{code} msg

The IB::Alert-class dispatches on the code of an incoming Alert-message. The
individual responses are defined in plugins/ib/alerts:

* base-alert:     the IB::Alert singleton, its default behaviour and the
                  ignore_alert / log_alert_in_* wrappers
* gateway-alerts: connectivity between IB and TWS lost(1101)/restored(2102)
* order-alerts:   rejected or deleted orders are recorded in the order_states of
                  the corresponding IB::Order

The alerts are NOT dispatched by the connection itself. To feed them into
IB::Alert, subscribe after activating the plugin:

  ib.activate_plugin 'alerts'
  ib.subscribe( :Alert ) { |msg| IB::Alert.send( "alert_#{msg.code}", msg ) }

The gateway- and order-alerts need the plugins they act upon to be activated as
well (connection-tools, managed-accounts, order-store).

=end

  %w[ base-alert gateway-alerts order-alerts ].each do | file |
    Connection.current.activate_plugin "alerts/#{file}"
  end
end
