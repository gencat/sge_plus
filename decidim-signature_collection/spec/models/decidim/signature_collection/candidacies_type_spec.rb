# frozen_string_literal: true

require "spec_helper"

module Decidim
  module SignatureCollection
    describe CandidaciesType do
      let(:candidacies_type) { build(:candidacies_type) }

      it "is valid" do
        expect(candidacies_type).to be_valid
      end

      describe "#elections" do
        it "accepts municipal elections" do
          candidacies_type.elections = :municipal

          expect(candidacies_type).to be_valid
          expect(candidacies_type).to be_elections_municipal
        end

        it "has a translation for every election in all the available locales" do
          described_class.elections.each_key do |election|
            %w(ca en es).each do |locale|
              key = "activerecord.attributes.decidim.signature_collection.candidacies_type.elections.#{election}"
              expect(I18n.exists?(key, locale)).to be(true), "missing #{locale}.#{key}"
            end
          end
        end
      end

      describe "::candidacies" do
        let(:organization) { create(:organization) }
        let(:candidacies_type) { create(:candidacies_type, organization:) }
        let(:scope) { create(:candidacies_type_scope, type: candidacies_type) }
        let!(:candidacy) { create(:candidacy, organization:, scoped_type: scope) }
        let!(:other_candidacy) { create(:candidacy) }

        it "returns candidacies" do
          expect(candidacies_type.candidacies).to include(candidacy)
          expect(candidacies_type.candidacies).not_to include(other_candidacy)
        end
      end

      describe "#minimum_signing_age?" do
        context "when minimum_signing_age is present" do
          let(:candidacies_type) { build(:candidacies_type, minimum_signing_age: 16) }

          it "returns true" do
            expect(candidacies_type.minimum_signing_age?).to be true
          end
        end

        context "when minimum_signing_age is nil" do
          let(:candidacies_type) { build(:candidacies_type, minimum_signing_age: nil) }

          it "returns false" do
            expect(candidacies_type.minimum_signing_age?).to be false
          end
        end

        context "when minimum_signing_age is zero" do
          let(:candidacies_type) { build(:candidacies_type, minimum_signing_age: 0) }

          it "returns true" do
            expect(candidacies_type.minimum_signing_age?).to be true
          end
        end
      end
    end
  end
end
