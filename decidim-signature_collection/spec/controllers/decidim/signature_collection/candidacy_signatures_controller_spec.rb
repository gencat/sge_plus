# frozen_string_literal: true

require "spec_helper"

module Decidim
  module SignatureCollection
    describe CandidacySignaturesController do
      routes { Decidim::SignatureCollection::Engine.routes }

      let(:organization) { create(:organization) }
      let(:candidacy) { create(:candidacy, organization:) }
      let(:user) { create(:user, :confirmed, organization:) }
      let(:document_number) { "12345678Z" }
      let(:params) do
        {
          candidacy_slug: candidacy.slug,
          candidacies_vote: {
            document_number:,
            document_type: 1,
            name: "John",
            first_surname: "Doe",
            date_of_birth: "1990-01-01",
            postal_code: "08001"
          }
        }
      end
      let(:signature_process) { instance_double("ValidSignador::StartSignatureProcess", call: signature_result) }
      let(:signature_result) { { success: true, sign_url: "https://signador.example.org/sign" } }

      before do
        request.env["decidim.current_organization"] = organization
        allow(ValidSignador::StartSignatureProcess).to receive(:new).and_return(signature_process)
      end

      context "when PUT fill_personal_data" do
        context "with a logged user" do
          before { sign_in user, scope: :user }

          it "creates an unsigned vote and redirects to Signador" do
            expect do
              put :store_personal_data, params:
            end.to change { CandidaciesVote.where(candidacy:).count }.by(1)

            expect(CandidaciesVote.last.encrypted_xml_doc_signed).to be_nil
            expect(response).to redirect_to("https://signador.example.org/sign")
          end

          context "when the signature process cannot be started" do
            let(:signature_result) { { success: false, error: "Signador unavailable" } }

            it "redirects back to the personal data step" do
              put(:store_personal_data, params:)

              expect(flash[:alert]).to be_present
              expect(response).to redirect_to(fill_personal_data_candidacy_signatures_path(candidacy))
            end
          end

          context "when the personal data is not valid" do
            let(:document_number) { "12345678A" }

            it "does not register the vote" do
              expect do
                put :store_personal_data, params:
              end.not_to(change { CandidaciesVote.where(candidacy:).count })

              expect(flash[:alert]).to be_present
              expect(response).to have_http_status(:ok)
            end
          end
        end

        context "with a guest user" do
          # Signer identity is verified by Signador, so no session is required.
          it "creates an unsigned vote and redirects to Signador" do
            expect do
              put :store_personal_data, params:
            end.to change { CandidaciesVote.where(candidacy:).count }.by(1)

            expect(response).to redirect_to("https://signador.example.org/sign")
          end
        end

        context "when signatures are not enabled" do
          let(:candidacy) { create(:candidacy, :created, organization:) }

          it "does not register the vote" do
            expect do
              put :store_personal_data, params:
            end.not_to(change { CandidaciesVote.where(candidacy:).count })
          end
        end
      end

      context "when GET fill_personal_data" do
        let(:candidacy) { create(:candidacy, :with_user_extra_fields_collection, organization:) }

        it "renders the personal data step" do
          sign_in user, scope: :user

          get :fill_personal_data, params: { candidacy_slug: candidacy.slug }

          expect(response).to have_http_status(:ok)
          expect(subject.helpers.current_candidacy).to eq(candidacy)
          expect(subject.helpers.extra_data_legal_information).to eq(candidacy.scoped_type.type.extra_fields_legal_information)
        end
      end

      describe "signature download" do
        render_views

        let(:signed_document) { "<xml>Signed document</xml>" }
        let(:encrypted_document) do
          DataEncryptor.new(secret: Rails.application.secret_key_base).encrypt(signed_document)
        end
        let!(:vote) { create(:candidacy_user_vote, candidacy:, encrypted_xml_doc_signed: encrypted_document, filename: "signature.xml") }

        shared_examples "a signer" do
          it "downloads the signed XML belonging to the current session" do
            session[:downloadable_candidacy_vote_id] = vote.id

            get :download, params: { candidacy_slug: candidacy.slug }

            expect(response).to have_http_status(:ok)
            expect(response.body).to eq(signed_document)
            expect(response.media_type).to eq("application/xml")
            expect(response.headers["Content-Disposition"]).to include("attachment", "signature.xml")
            expect(response.headers["Cache-Control"]).to include("no-store")
          end

          it "does not expose a signature without the session grant" do
            get :download, params: { candidacy_slug: candidacy.slug, id: vote.id }

            expect(response).to have_http_status(:not_found)
          end

          it "does not expose a signature for a different candidacy" do
            other_vote = create(:candidacy_user_vote, encrypted_xml_doc_signed: encrypted_document)
            session[:downloadable_candidacy_vote_id] = other_vote.id

            get :download, params: { candidacy_slug: candidacy.slug }

            expect(response).to have_http_status(:not_found)
          end

          it "does not download an unsigned vote" do
            vote.update!(encrypted_xml_doc_signed: nil)
            session[:downloadable_candidacy_vote_id] = vote.id

            get :download, params: { candidacy_slug: candidacy.slug }

            expect(response).to have_http_status(:not_found)
          end

          it "makes the download available on the confirmation page" do
            session[:downloadable_candidacy_vote_id] = vote.id

            get :finish, params: { candidacy_slug: candidacy.slug }

            expect(response.body).to include(download_candidacy_signatures_path(candidacy))
          end

          it "allows the download after the candidacy has closed" do
            candidacy.update!(state: "accepted")
            session[:downloadable_candidacy_vote_id] = vote.id

            get :download, params: { candidacy_slug: candidacy.slug }

            expect(response.body).to eq(signed_document)
          end

          it "does not show a download link without a session grant" do
            get :finish, params: { candidacy_slug: candidacy.slug }

            expect(response.body).not_to include(download_candidacy_signatures_path(candidacy))
            expect(response.body).to include(I18n.t("decidim.signature_collection.candidacy_signatures.finish.download_unavailable", locale: :en))
          end
        end

        context "with a guest user" do
          include_examples "a signer"
        end

        context "with a logged user" do
          before { sign_in user, scope: :user }

          include_examples "a signer"
        end
      end
    end
  end
end
