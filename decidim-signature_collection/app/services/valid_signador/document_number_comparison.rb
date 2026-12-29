# frozen_string_literal: true

module ValidSignador
  class DocumentNumberComparison
    class InvalidDocument < StandardError; end

    XMLDSIG_NAMESPACE = "http://www.w3.org/2000/09/xmldsig#"
    DOCUMENT_NUMBER = /\A(?:\d{8}[A-Z]|[XYZ]\d{7}[A-Z])\z/

    def self.match?(signed_document)
      new(signed_document).match?
    end

    def initialize(signed_document)
      @signed_document = signed_document
    end

    def match?
      document = parse_document
      xml_number = document_number(document)
      certificate_number = certificate_number(document)
      raise InvalidDocument unless DOCUMENT_NUMBER.match?(xml_number) && DOCUMENT_NUMBER.match?(certificate_number)

      xml_number == certificate_number
    rescue Nokogiri::XML::SyntaxError, ArgumentError, OpenSSL::X509::CertificateError
      raise InvalidDocument
    end

    private

    def parse_document
      document = Nokogiri::XML(@signed_document) { |config| config.strict.nonet }
      raise InvalidDocument if document.internal_subset || document.external_subset

      document
    end

    def document_number(document)
      numbers = document.xpath("/oce/avalcandidatura/avalista/id")
      raise InvalidDocument unless numbers.one? && numbers.first.element_children.empty?

      normalize(numbers.first.text)
    end

    def certificate_number(document)
      signatures = document.xpath("/oce/ds:Signature", "ds" => XMLDSIG_NAMESPACE)
      raise InvalidDocument unless signatures.one?

      certificates = signatures.first.xpath("./ds:KeyInfo/ds:X509Data/ds:X509Certificate", "ds" => XMLDSIG_NAMESPACE)
      raise InvalidDocument unless certificates.one?

      certificate_data = Base64.strict_decode64(certificates.first.text.gsub(/\s+/, ""))
      certificate = OpenSSL::X509::Certificate.new(certificate_data)
      serial_numbers = certificate.subject.to_a.select { |name, _value, _type| ["serialNumber", "2.5.4.5"].include?(name) }
      raise InvalidDocument unless serial_numbers.one?

      normalize(serial_numbers.first[1].strip.sub(/\A(?:IDCES-|PNOES-)/i, ""))
    end

    def normalize(number)
      number.strip.upcase
    end
  end
end
