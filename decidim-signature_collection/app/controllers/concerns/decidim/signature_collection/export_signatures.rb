# frozen_string_literal: true

require "active_support/concern"

module Decidim
  module SignatureCollection
    module ExportSignatures
      extend ActiveSupport::Concern

      def export_votes
        enforce_permission_to :export_votes, :candidacy, candidacy: current_candidacy

        votes = current_candidacy.votes.with_xml_signed.map(&:sha1)
        csv_data = CSV.generate(headers: false) do |csv|
          votes.each do |sha1|
            csv << [sha1]
          end
        end

        respond_to do |format|
          format.csv { send_data csv_data, file_name: "votes.csv" }
        end
      end

      def export_pdf_signatures
        enforce_permission_to :export_pdf_signatures, :candidacy, candidacy: current_candidacy

        @votes = current_candidacy.votes.with_xml_signed

        pdf_export = Decidim::Exporters::CandidacyVotesPDF.new(@votes, current_candidacy).export

        output = if pdf_signature_service
                   pdf_signature_service.new(pdf: pdf_export.read).signed_pdf
                 else
                   pdf_export.read
                 end

        respond_to do |format|
          format.pdf do
            send_data(output, filename: "signatures_#{current_candidacy.id}.pdf", type: "application/pdf")
          end
        end
      end

      def export_xml_signatures
        enforce_permission_to :export_xml_signatures, :candidacy, candidacy: current_candidacy

        votes_with_xml = current_candidacy.votes.with_xml_signed
        return render(plain: I18n.t("decidim.signature_collection.export.xml.no_files"), status: :not_found) if votes_with_xml.empty?

        filename, archive = Decidim::SignatureCollection::SignedXmlArchive.new(votes_with_xml).build

        respond_to do |format|
          format.any { send_data archive, filename:, type: "application/zip" }
        end
      rescue Decidim::SignatureCollection::SignedXmlArchive::InvalidXml
        render plain: I18n.t("decidim.signature_collection.export.xml.invalid_files"), status: :unprocessable_entity
      end

      private

      def pdf_signature_service
        @pdf_signature_service ||= Decidim.pdf_signature_service.to_s.safe_constantize
      end
    end
  end
end
