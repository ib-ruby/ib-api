module IB
  module Messages
    module Outgoing
      extend Messages # def_message macros

      PlaceOrder = def_message [ 3,0  ]

      class PlaceOrder
        def encode
          order = @data[:order]
          contract = @data[:contract]
          contract = order.contract unless contract.is_a? IB::Contract

          error 'contract has to be specified' unless contract.is_a? IB::Contract

          # send place order msg
          fields = [ super,
                    contract.serialize_short(:primary_exchange, :sec_id_type),
                    order.serialize_main_order_fields,
                    order.serialize_extended_order_fields,
                    order.serialize_combo_legs(contract),
                    order.serialize_auxilery_order_fields # including advisory order fields
                    ]

          fields.push(order.model_code)

          fields += [
            order[:short_sale_slot],
            order.designated_location
          ]

          fields.push(order.exempt_code)

          fields.push(order[:oca_type])
          fields += [
            order[:rule_80a],
            order.settling_firm,
            order.all_or_none,
            order.min_quantity,
            order.percent_offset,
            false,
            false,
            '',
            order[:auction_strategy],
            order.serialize_advanced_option_order_fields,
            order.override_percentage_constraints,
            order.serialize_volatility_order_fields,
            order.serialize_delta_neutral_order_fields
          ]

          fields += [
            order.continuous_update,
            order[:reference_price_type],
            order.trail_stop_price,
            order.trailing_percent
          ]

          fields << order.serialize_scale_order_fields

          fields.push order.hedge_type
          fields.push order.hedge_param
          fields.push order.opt_out_smart_routing

          fields.push order.clearing_account
          fields.push order.clearing_intent

          fields.push(order.not_held)

          fields << contract.serialize_under_comp
          fields << order.serialize_algo

          fields.push(order.algo_id)
          fields.push(order.what_if)
          fields.push(order.serialize_misc_options)
          fields.push(order.solicided)
          fields << [order.random_size, order.random_price]

          fields << order.serialize_pegged_order_fields
          fields << order.serialize_conditions
          fields << [
            order.adjusted_order_type,
            order.trigger_price,
            order.limit_price_offset,
            order.adjusted_stop_price,
            order.adjusted_stop_limit_price,
            order.adjusted_trailing_amount,
            order.adjustable_trailing_unit
          ]

          fields.push(order.ext_operator)

          fields << order.serialize_soft_dollar_tier

          fields.push(order.cash_qty)

          fields << order.serialize_mifid_order_fields

          fields.push(order.dont_use_auto_price_for_hedge)

          fields.push(order.is_O_ms_container)

          fields.push(order.discretionary_up_to_limit_price)
          fields.push(order.use_price_management_algo)
          fields.push(order.duration)
          fields.push(order.post_to_ats)
          fields.push(order.auto_cancel_parent)

          if server_version >= KNOWN_SERVERS[:min_server_ver_advanced_order_reject]
            fields.push(order.advanced_order_reject)
          end

          if server_version >= KNOWN_SERVERS[:min_server_ver_manual_order_time]
            fields.push(order.manual_order_time)
          end

          fields << order.serialize_peg_best_and_mid

          if server_version >= KNOWN_SERVERS[:min_server_ver_customer_account]
            fields.push(order.customer_account)
          end

          if server_version >= KNOWN_SERVERS[:min_server_ver_professional_customer]
            fields.push(order.professional_account)
          end

          fields
        end
      end
    end
  end
end
