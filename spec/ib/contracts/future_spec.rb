require 'main_helper'
require 'contract_helper'

# to_human shows the multiplier because several of the predefined futures share
# symbol, expiry and currency: DAX is quoted as full contract (25) and as mini (5),
# ESTX50 as full (10), mini and micro (1). Without the multiplier they print alike.
RSpec.describe 'IB::Future#to_human', :connected => true, :integration => true do

  before(:all) do
    establish_contract_connection
    ib = IB::Connection.current
    ib.activate_plugin 'verify'
    ib.activate_plugin 'symbols'
  end

  after(:all) do
    close_connection
  end

  let(:futures) { IB::Symbols::Futures }

  describe "the predefined contracts" do
    it "tells the mini from the full contract of the same symbol" do
      expect(futures.stoxx.to_human).to include "(10)"
      expect(futures.mini_stoxx.to_human).to include "(1)"
      expect(futures.stoxx.to_human).not_to eq futures.mini_stoxx.to_human
      expect(futures.dax.to_human).not_to eq futures.mini_dax.to_human
    end

    it "keeps symbol, expiry and currency around the multiplier" do
      future = futures.es
      expect(future.to_human).to eq "<Future: ES (50) #{future.expiry} USD>"
    end

    it "shows the multiplier of a currency future" do
      expect(futures.eur.to_human).to include "(12500)"
      expect(futures.jpy.to_human).to include "(12500000)"
    end

    context "of a contract defined without multiplier" do
      subject { futures.vix }

      it "shows the missing multiplier as zero" do
        expect(subject.multiplier.to_i).to eq 0
        expect(subject.to_human).to eq "<Future: VIX (0) #{subject.expiry} USD>"
      end
    end
  end

  # RequestContractData is no market data subscription, it is answered on the
  # paper account as well. The multiplier comes back with the contract data
  # (messages/incoming/contract_data.rb), not from the definitions above.
  # The currency futures (:eur, :gbp, :jpy) are missing on purpose: their symbol is
  # the currency itself and TWS answers RequestContractData with nothing at all,
  # which verify reports as IB::VerifyError
  describe "a contract verified against TWS" do
    [:es, :zn, :nq, :dax, :stoxx].each do |name|
      context "the #{name} future" do
        subject(:verified) { futures.send(name).verify.first }

        it { is_expected.to be_a IB::Future }

        it "prints the multiplier delivered by TWS" do
          expect(verified.to_human).to include "(#{verified.multiplier.to_i})"
          expect(verified.multiplier.to_i).to eq futures.send(name).multiplier.to_i
        end
      end
    end
  end
end
