# frozen_string_literal: true

require "zip"

module Decidim
  module SignatureCollection
    class SignedXmlArchive
      class InvalidXml < StandardError; end

      def initialize(votes)
        @votes = votes
      end

      def build
        encryptor = DataEncryptor.new(secret: Rails.application.secret_key_base)
        groups = {}

        @votes.each do |vote|
          xml = encryptor.decrypt(vote.encrypted_xml_doc_signed)
          fields = candidacy_fields(xml)
          groups[fields] ||= []
          groups[fields] << [vote.filename.presence || "vote_#{vote.id}.xml", xml]
        end

        archives = groups.map do |fields, entries|
          ["#{fields.join(".")}.zip", zip(entries)]
        end
        raise InvalidXml if archives.map(&:first).uniq.size != archives.size

        return archives.first if archives.one?

        ["signatures.zip", zip(archives)]
      end

      private

      def candidacy_fields(xml)
        document = Nokogiri::XML(xml) { |config| config.strict.nonet }
        candidacies = document.xpath("/oce/candidatura")
        raise InvalidXml unless candidacies.one?

        %w(elecciones circumscripcion nombre).map do |field|
          nodes = candidacies.first.xpath("./#{field}")
          raise InvalidXml unless nodes.one? && nodes.first.element_children.empty?

          value = nodes.first.text
          raise InvalidXml if value.blank? || value.match?(%r{[<>:"/\\|?*\x00-\x1f]})

          value
        end
      rescue Nokogiri::XML::SyntaxError
        raise InvalidXml
      end

      def zip(entries)
        buffer = Zip::OutputStream.write_buffer do |stream|
          entries.each do |filename, contents|
            entry = Zip::Entry.new("", filename)
            entry.gp_flags |= Zip::Entry::EFS
            stream.put_next_entry(entry)
            stream.write(contents)
          end
        end
        buffer.string
      end
    end
  end
end
