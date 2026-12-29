# frozen_string_literal: true

require "rails_helper"

RSpec.describe ValidSignador::CallbacksController do
  describe "POST #create" do
    let(:token) { "test-token-123" }
    let(:document_number) { "12345678Z" }
    let(:signer_number) { "IDCES-12345678Z" }
    let(:signed_xml) do
      <<~XML
        <oce xmlns:ds="http://www.w3.org/2000/09/xmldsig#">
          <avalcandidatura><avalista><id>#{document_number}</id></avalista></avalcandidatura>
          <ds:Signature>
            <ds:KeyInfo><ds:X509Data><ds:X509Certificate>#{certificate_for(signer_number)}</ds:X509Certificate></ds:X509Data></ds:KeyInfo>
            <ds:Object><ds:Signature><ds:KeyInfo><ds:X509Data><ds:X509Certificate>#{certificate_for("87654321X")}</ds:X509Certificate></ds:X509Data></ds:KeyInfo></ds:Signature></ds:Object>
          </ds:Signature>
        </oce>
      XML
    end
    let(:signed_result) { Base64.strict_encode64(signed_xml) }
    let!(:vote) { create(:candidacy_user_vote, signador_token: token) }
    let(:client) { instance_double(ValidSignador::Client) }

    def certificate_for(serial_number)
      key = OpenSSL::PKey::EC.generate("prime256v1")
      certificate = OpenSSL::X509::Certificate.new
      certificate.version = 2
      certificate.serial = 1
      certificate.subject = OpenSSL::X509::Name.parse("/serialNumber=#{serial_number}")
      certificate.issuer = certificate.subject
      certificate.public_key = key
      certificate.not_before = Time.current
      certificate.not_after = 1.day.from_now
      certificate.sign(key, OpenSSL::Digest.new("SHA256"))
      Base64.strict_encode64(certificate.to_der)
    end

    before do
      allow(ValidSignador::Client).to receive(:new).and_return(client)
    end

    context "when process state exists in session" do
      let(:process_state) do
        {
          token: token,
          candidacy_id: vote.candidacy.id,
          document_original: "<xml>Original</xml>",
          timestamp_inici: Time.current.iso8601,
          redirect_url: "/candidacies/1"
        }
      end

      before do
        session[:valid_signador_process] = process_state
      end

      context "with successful signature" do
        let(:params) do
          {
            token_id: token,
            status: "OK",
            signResult: signed_result
          }
        end

        let(:get_signature_response) do
          {
            "status" => "OK",
            "signResult" => signed_result,
            "type" => "XML"
          }
        end

        before do
          allow(client).to receive(:get_signature).with(token: token).and_return(get_signature_response)
        end

        it "processes the signed document" do
          post :create, params: params

          expect(response).to redirect_to("/candidacies/#{vote.candidacy.slug}/signatures/finish")
        end

        it "keeps the vote with the signed document" do
          expect { post :create, params: params }.not_to change(Decidim::SignatureCollection::CandidaciesVote, :count)
          expect(vote.reload.encrypted_xml_doc_signed).to be_present
          expect(session[:downloadable_candidacy_vote_id]).to eq(vote.id)
        end

        it "does not grant download access to a different signing session" do
          session[:valid_signador_process] = process_state.merge(token: "another-token")
          session[:downloadable_candidacy_vote_id] = vote.id

          post :create, params: params

          expect(session[:downloadable_candidacy_vote_id]).to be_nil
        end

        context "with a differently cased document number" do
          let(:document_number) { "12345678z" }

          it "accepts the matching document number" do
            post :create, params: params

            expect(vote.reload.encrypted_xml_doc_signed).to be_present
          end
        end

        context "with a NIE in the certificate" do
          let(:document_number) { "X1234567L" }
          let(:signer_number) { "PNOES-X1234567L" }

          it "accepts the matching document number" do
            post :create, params: params

            expect(vote.reload.encrypted_xml_doc_signed).to be_present
          end
        end

        context "with a different document number in the certificate" do
          let(:signer_number) { "IDCES-87654321X" }

          it "rejects the signature without counting it" do
            candidacy = vote.candidacy
            post :create, params: params

            expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
            expect(candidacy.reload.votes.with_xml_signed.count).to eq(0)
            expect(candidacy.online_votes_count).to eq(0)
            expect(session[:downloadable_candidacy_vote_id]).to be_nil
            expect(response).to redirect_to("/candidacies/#{candidacy.slug}/signatures/fill_personal_data")
            expect(flash[:alert]).to eq(I18n.t("decidim.signature_collection.candidacy_votes.signer_document_mismatch"))
          end
        end

        context "when the main signature has no certificate" do
          let(:signed_xml) do
            '<oce xmlns:ds="http://www.w3.org/2000/09/xmldsig#"><avalcandidatura><avalista><id>12345678Z</id></avalista></avalcandidatura><ds:Signature/></oce>'
          end

          it "rejects the signature" do
            post :create, params: params

            expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
            expect(flash[:alert]).to eq(I18n.t("decidim.signature_collection.candidacy_votes.signer_document_unavailable"))
          end
        end

        context "when the document number is missing from the XML" do
          let(:signed_xml) { super().sub("<id>#{document_number}</id>", "") }

          it "rejects the signature" do
            post :create, params: params

            expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
            expect(flash[:alert]).to eq(I18n.t("decidim.signature_collection.candidacy_votes.signer_document_unavailable"))
          end
        end

        context "when the encoded certificate is invalid" do
          let(:signed_xml) { super().sub(%r{(<ds:X509Certificate>).*?(</ds:X509Certificate>)}, '\1invalid\2') }

          it "rejects the signature" do
            post :create, params: params

            expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
            expect(flash[:alert]).to eq(I18n.t("decidim.signature_collection.candidacy_votes.signer_document_unavailable"))
          end
        end

        context "when the XML has multiple main signatures" do
          let(:signed_xml) { super().sub("</oce>", "<ds:Signature/></oce>") }

          it "rejects the ambiguous signature" do
            post :create, params: params

            expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
            expect(flash[:alert]).to eq(I18n.t("decidim.signature_collection.candidacy_votes.signer_document_unavailable"))
          end
        end
      end

      context "with signature error" do
        let(:params) do
          {
            token_id: token,
            status: "KO",
            error: "User cancelled signature"
          }
        end

        let(:get_signature_response) do
          {
            "status" => "KO",
            "message" => "User cancelled signature"
          }
        end

        before do
          allow(client).to receive(:get_signature).with(token: token).and_return(get_signature_response)
        end

        it "redirects with error message" do
          post :create, params: params

          expect(response).to redirect_to("/candidacies/#{vote.candidacy.slug}/signatures/fill_personal_data")
          expect(flash[:alert]).to include("User cancelled signature")
        end

        it "removes the unsigned vote" do
          expect { post :create, params: params }.to change(Decidim::SignatureCollection::CandidaciesVote, :count).by(-1)
          expect(Decidim::SignatureCollection::CandidaciesVote.find_by(id: vote.id)).to be_nil
        end

        context "when the vote was already signed" do
          let!(:vote) { create(:candidacy_user_vote, signador_token: token, encrypted_xml_doc_signed: "already signed") }

          it "does not remove the vote" do
            expect { post :create, params: params }.not_to change(Decidim::SignatureCollection::CandidaciesVote, :count)
          end
        end
      end

      context "when Signador request fails" do
        let(:params) { { token_id: token } }

        before do
          allow(client).to receive(:get_signature).and_raise(ValidSignador::ApiError, "Server error")
        end

        it "removes the unsigned vote and redirects with error" do
          expect { post :create, params: params }.to change(Decidim::SignatureCollection::CandidaciesVote, :count).by(-1)
          expect(response).to redirect_to("/candidacies/#{vote.candidacy.slug}/signatures/fill_personal_data")
          expect(flash[:alert]).to include("Server error")
        end
      end

      context "with mismatched token" do
        let(:different_token) { "different-token" }
        let(:params) do
          {
            token_id: different_token,
            status: "OK",
            signResult: signed_result
          }
        end

        it "returns error" do
          post :create, params: params, format: :json

          expect(response).to be_redirect
          expect(flash[:alert]).to be_present
        end
      end

      context "without signed result" do
        let(:params) do
          {
            token_id: token,
            status: "OK"
          }
        end

        let(:get_signature_response) do
          {
            "status" => "OK",
            "type" => "XML"
          }
        end

        before do
          allow(client).to receive(:get_signature).with(token: token).and_return(get_signature_response)
        end

        it "redirects with error" do
          post :create, params: params
          expect(response).to redirect_to("/candidacies/#{vote.candidacy.slug}/signatures/fill_personal_data")
          expect(flash[:alert]).to be_present
        end

        it "removes the unsigned vote" do
          expect { post :create, params: params }.to change(Decidim::SignatureCollection::CandidaciesVote, :count).by(-1)
        end
      end
    end

    context "when no process state exists in session" do
      let(:params) do
        {
          token_id: token,
          status: "OK",
          signResult: signed_result
        }
      end

      let(:get_signature_response) do
        {
          "status" => "OK",
          "signResult" => signed_result,
          "type" => "XML"
        }
      end

      before do
        allow(client).to receive(:get_signature).with(token: token).and_return(get_signature_response)
      end

      it "processes normally even without session state" do
        post :create, params: params

        expect(response).to be_redirect
        expect(session[:downloadable_candidacy_vote_id]).to be_nil
      end
    end
  end
end
