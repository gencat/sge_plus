# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Signed XML download" do
  let(:organization) { create(:organization) }
  let(:candidacy) { create(:candidacy, organization:) }
  let(:token) { "signador-test-token" }
  let(:signed_document) { "<xml>Signed document</xml>" }
  let(:signador_request) { instance_double(ValidSignador::Request) }
  let(:configuration) { instance_double(ValidSignador::Configuration, base_url: "https://signador.example.org") }
  let(:signature_path) { "/candidacies/#{candidacy.slug}/signatures" }

  before do
    host! organization.host
    allow(ValidSignador::Configuration).to receive(:new).and_return(configuration)
    allow(ValidSignador::Request).to receive(:new).and_return(signador_request)
    allow(signador_request).to receive(:get).with("/signador/initProcess").and_return("status" => "OK", "token" => token)
    allow(signador_request).to receive(:post).with("/signador/startSignProcess", anything).and_return("status" => "OK")
    allow(signador_request).to receive(:get).with("/signador/getSignature?identificador=#{token}").and_return(
      "status" => "OK", "signResult" => Base64.strict_encode64(signed_document)
    )
  end

  it "lets a guest download only in the browser session that started signing" do
    put "#{signature_path}/fill_personal_data", params: {
      candidacies_vote: {
        document_number: "12345678Z",
        document_type: 1,
        name: "John",
        first_surname: "Doe",
        date_of_birth: "1990-01-01",
        postal_code: "08001"
      }
    }
    expect(response).to redirect_to("https://signador.example.org/signador/?id=#{token}")

    get "/valid_signador/callback", params: { token_id: token }
    expect(response).to redirect_to("#{signature_path}/finish")

    get "#{signature_path}/finish"
    expect(response.body).to include("#{signature_path}/download")

    get "#{signature_path}/download"
    expect(response.body).to eq(signed_document)

    other_browser = open_session
    other_browser.host! organization.host
    other_browser.get "#{signature_path}/download"
    expect(other_browser.response).to have_http_status(:not_found)
  end
end
