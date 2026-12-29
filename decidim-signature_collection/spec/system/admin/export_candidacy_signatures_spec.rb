# frozen_string_literal: true

require "spec_helper"

describe "Admin export candidacies' signature" do
  include_context "when admins candidacy"

  let!(:votes) { create_list(:candidacy_user_vote, 5, candidacy:) }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  around(:example, :utf8_download) do |example|
    original_locale = ENV.fetch("LC_ALL", nil)
    ENV["LC_ALL"] = "C.UTF-8"
    Capybara.using_driver(:headless_chrome) { Capybara.current_session.driver.quit }
    example.run
  ensure
    ENV["LC_ALL"] = original_locale
  end

  it "downloads the PDF file", :download do
    visit decidim_admin_candidacies.candidacies_path

    within "tr", text: translated(candidacy.title) do
      find("button[data-controller='dropdown']").click
      click_on "Edit"
    end

    click_on "Export PDF of signatures"

    filename = "signatures_#{candidacy.id}.pdf"
    expect(File.basename(download_path(filename))).to eq(filename)
  end

  it "downloads the signed XML archive with the election, constituency and candidacy in its name", :download, :utf8_download do
    xml = "<oce><candidatura><elecciones>CONGRESO Y SENADO</elecciones><circumscripcion>Almería</circumscripcion><nombre>Candidatura1</nombre></candidatura><Signature/></oce>"
    encryptor = Decidim::SignatureCollection::DataEncryptor.new(secret: Rails.application.secret_key_base)
    votes.first.update!(encrypted_xml_doc_signed: encryptor.encrypt(xml), filename: "aval.xml")

    visit decidim_admin_candidacies.candidacies_path
    within "tr", text: translated(candidacy.title) do
      find("button[data-controller='dropdown']").click
      click_on "Edit"
    end
    click_on "Export XML of signatures"

    filename = "CONGRESO Y SENADO.Almería.Candidatura1.zip"
    Zip::File.open(download_path(filename)) do |zip|
      expect(zip.entries.map(&:name)).to eq(["aval.xml"])
      expect(zip.read("aval.xml")).to eq(xml.b)
    end
  end
end
