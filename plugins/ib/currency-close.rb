module IB
=begin

Plugin which closes a currency balance: it builds the forex order which swaps the
balance of one currency into the base currency of the account.

TWS quotes a pair in one direction only and its quantity fields follow that
direction: total_quantity is denominated in the first, cash_qty in the second
currency of the pair. Measured against TWS: an EURAUD order with cash_qty 1000
comes back with total_quantity 608.59.

Depends on the advanced-account plugin for account_data_scan and place_order.

Public API
==========

Extends IB::Account

   account.base_currency                 # => "EUR"
   account.currency_balance("AUD")       # => 11690.8
   account.currency_close_order("AUD")   # => [ IB::Order, IB::Forex ]
   account.close_currency("AUD")         # => places that order

=end

  module CurrencyClose
    # the strong currencies in IB's quotation order: AUD against EUR is quoted as
    # EURAUD, a AUDEUR contract does not exist
    CURRENCY_HIERARCHY = %w[ EUR GBP AUD NZD USD CAD CHF SGD NOK SEK DKK HKD JPY CNH ].freeze

    # the currency the account values are reported in
    def base_currency
      currency = account_data_scan(/NetLiquidation$/).first&.currency
      error "Base currency unknown, read the account data first" unless currency
      currency
    end

    def currency_balance(currency)
      account_data_scan(/TotalCashBalance/, currency.to_s.upcase).first&.value.to_f
    end

=begin rdoc
  The order which swaps +currency+ into the base currency: sell what is held,
  buy back what is owed. Returns <b>[ IB::Order, IB::Forex ]</b> and raises
  IB::Error if there is nothing to close.
=end
    def currency_close_order(currency, amount: currency_balance(currency))
      currency = currency.to_s.upcase
      base = base_currency
      error "#{currency} is the base currency of #{to_human}" if currency == base

      first, second = quoted_pair(currency, base)
      error "No #{currency} balance to close on #{to_human}" if amount.round(2).zero?

      held_first_leg = currency == first
      quantity = amount.abs.round(2)

      order = Order.new(action: (amount.positive? == held_first_leg) ? :sell : :buy,
                        total_quantity: (held_first_leg ? quantity : 0),
                        cash_qty: (held_first_leg ? 0 : quantity),
                        order_type: 'MKT', tif: 'DAY')

      # local_symbol has to stay empty, TWS does not resolve a CASH contract carrying
      # one. The description keeps place_order from verifying the contract: that
      # request is guarded by a 1.1 second watchdog and times out on a busy TWS
      [ order, Forex.new(symbol: first, currency: second, exchange: 'IDEALPRO',
                         description: "#{first}#{second}") ]
    end

    def close_currency(currency, amount: currency_balance(currency))
      order, contract = currency_close_order(currency, amount: amount)
      place_order(order: order, contract: contract, auto_adjust: false)
    end

    private

    # TWS lists a pair in one direction only, so the strong currency goes first
    def quoted_pair(currency, base)
      ranks = [ currency, base ].map { |c| CURRENCY_HIERARCHY.index(c) }
      error "No currency pair known for #{currency}/#{base}" if ranks.compact.size < 2

      ranks.first <= ranks.last ? [ currency, base ] : [ base, currency ]
    end
  end

  class Account
    include CurrencyClose
  end
end
