require "rexml/document"

module IB
  module Messages
    module Incoming

      extend Messages # def_message macros


      # Receives previously requested FA configuration information from TWS.
      ReceiveFA =
          def_message 16, [:type, :int], # type of Financial Advisor configuration data
                      #                    being received from TWS. Valid values include:
                      #                    1 = GROUPS, 2 = PROFILE, 3 = ACCOUNT ALIASES
                      [:xml, :xml] # XML string with requested FA configuration information.

        class ReceiveFA
          def accounts
            document = xml.is_a?(String) ? REXML::Document.new(xml) : xml
            document.elements.to_a("//AccountAlias").map do |node|
              Account.new(
                account: node.elements["account"]&.text,
                alias: node.elements["alias"]&.text
              )
            end
          end

          def to_human
            "<FA: #{accounts.map(&:to_human).join(" - ")}>"
          end
        end
    end
  end
end
