# frozen_string_literal: true

require "decidim/components/namer"
require "decidim/seeds"

module Decidim
  module SignatureCollection
    class Seeds < Decidim::Seeds
      def call
        create_content_block!

        3.times do |_n|
          type = create_candidacy_type!

          organization.top_scopes.each do |scope|
            create_candidacy_type_scope!(scope:, type:)
          end
        end

        Decidim::SignatureCollection::Candidacy.states.keys.each do |state|
          Decidim::SignatureCollection::Candidacy.skip_callback(:save, :after, :notify_state_change, raise: false)
          Decidim::SignatureCollection::Candidacy.skip_callback(:create, :after, :notify_creation, raise: false)

          candidacy = create_candidacy!(state:)

          create_candidacy_votes!(candidacy:) if %w(open rejected accepted).include? state

          Decidim::Comments::Seed.comments_for(candidacy)

          create_attachment(attached_to: candidacy, filename: "city.jpeg")
        end
      end

      def create_content_block!
        Decidim::ContentBlock.create(
          organization:,
          weight: 33,
          scope_name: :homepage,
          manifest_name: :highlighted_candidacies,
          published_at: Time.current
        )
      end

      def create_candidacy_type!
        Decidim::SignatureCollection::CandidaciesType.create!(
          title: Decidim::Faker::Localized.sentence(word_count: 5),
          description: Decidim::Faker::Localized.sentence(word_count: 25),
          organization:,
          signature_period_start: 7.days.ago,
          signature_period_end: 7.days.from_now,
          banner_image: ::Faker::Boolean.boolean(true_ratio: 0.5) ? banner_image : nil # Keep after organization
        )
      end

      def create_candidacy_type_scope!(scope:, type:)
        n = rand(3)
        Decidim::SignatureCollection::CandidaciesTypeScope.create(
          type:,
          scope:,
          supports_required: (n + 1) * 1000
        )
      end

      def create_candidacy!(state:)
        published_at = %w(open rejected accepted).include?(state) ? 7.days.ago : nil

        params = {
          title: Decidim::Faker::Localized.sentence(word_count: 3),
          description: Decidim::Faker::Localized.sentence(word_count: 25),
          scoped_type: Decidim::SignatureCollection::CandidaciesTypeScope.all.sample,
          state:,
          signature_type: "online",
          signature_start_date: Date.current - 7.days,
          signature_end_date: Date.current + 7.days,
          published_at:,
          author: Decidim::User.all.sample,
          organization:
        }

        candidacy = Decidim.traceability.perform_action!(
          "publish",
          Decidim::SignatureCollection::Candidacy,
          organization.users.first,
          visibility: "all"
        ) do
          Decidim::SignatureCollection::Candidacy.create!(params)
        end
        candidacy.add_to_index_as_search_resource

        candidacy
      end

      def create_candidacy_votes!(candidacy:)
        encryptor = Decidim::SignatureCollection::DataEncryptor.new(secret: Rails.application.secret_key_base)

        rand(50).times do
          candidacy.votes.create!(
            hash_id: SecureRandom.hex,
            filename: "seeded-demo-signature.xml",
            encrypted_xml_doc_signed: encryptor.encrypt("<signed-document>Seed data</signed-document>")
          )
        end

        candidacy.update_online_votes_counters
      end

      def create_component!(candidacy:, component_name:)
        component = Decidim::Component.create!(
          name: Decidim::Components::Namer.new(candidacy.organization.available_locales, component_name).i18n_name,
          manifest_name: component_name,
          published_at: Time.current,
          participatory_space: candidacy
        )

        return unless component_name.in? ["pages", :pages]

        Decidim::Pages::CreatePage.call(component) do
          on(:invalid) { raise "Cannot create page" }
        end
      end
    end
  end
end
