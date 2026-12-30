# frozen_string_literal: true

require "spec_helper"
require "open3"
require_relative "../config/environment"

RSpec.describe "Signature collection without optional Decidim modules" do # rubocop:disable RSpec/DescribeClass
  describe "homepage CTA" do
    let(:cell) { Decidim::ContentBlocks::HeroCell.allocate }
    let(:settings) { double(cta_button_path: nil) }

    before do
      allow(cell).to receive(:model).and_return(double(settings:))
      allow(cell).to receive(:current_user).and_return(nil)
      allow(cell).to receive(:current_organization).and_return(double(sign_up_enabled?: true))
      allow(cell).to receive(:decidim).and_return(double(new_user_registration_path: "/users/sign_up"))
    end

    it "uses the registration path when participatory processes are absent" do
      expect(cell.send(:cta_button_path)).to eq("/users/sign_up")
    end

    it "preserves a configured CTA" do
      allow(settings).to receive(:cta_button_path).and_return("en" => "/candidacies")
      allow(cell).to receive(:translated_attribute).and_return("/candidacies")

      expect(cell.send(:cta_button_path)).to eq("/candidacies")
    end

    it "uses the sign-in path when registration is disabled" do
      allow(cell).to receive(:current_organization).and_return(double(sign_up_enabled?: false))
      allow(cell).to receive(:decidim).and_return(double(new_user_session_path: "/users/sign_in"))

      expect(cell.send(:cta_button_path)).to eq("/users/sign_in")
    end
  end

  it "does not render a highlighted process when that module is absent" do
    helper = Object.new.extend(SgePlus::MenuHelperWithoutParticipatoryProcesses)

    expect(helper.menu_highlighted_participatory_process).to be_nil
  end

  it "renders the CSV census workflow icon without the meetings module" do
    view = ActionView::Base.empty
    view.extend(Decidim::LayoutHelper)
    allow(view).to receive(:asset_pack_path).and_return("/icons.svg")
    icon = Decidim::Verifications.find_workflow_manifest(:csv_census).icon

    expect(view.icon(icon)).to include("#ri-community-line")
  end

  it "keeps the existing GraphQL filter and sort types" do
    arguments = Decidim::Api::QueryType.fields.fetch("candidacies").arguments

    expect(arguments.fetch("filter").type.unwrap.graphql_name).to eq("ParticipatoryProcessFilter")
    expect(arguments.fetch("order").type.unwrap.graphql_name).to eq("ParticipatoryProcessSort")
    expect(arguments.fetch("order").type.unwrap.arguments).to include("id", "startDate", "publishedAt")
  end

  it "loads database tasks without the Decidim metagem" do
    output, status = Open3.capture2e(
      { "RUBYLIB" => nil, "DISABLE_SPRING" => "1" },
      RbConfig.ruby, Rails.root.join("bin/rails").to_s, "-T"
    )

    expect(status).to be_success
    expect(output).to include("db:seed", "db:migrate")
  end

  it "eager loads the application in production without the Decidim metagem" do
    output, status = Open3.capture2e(
      {
        "RAILS_ENV" => "production",
        "RUBYLIB" => nil,
        "DISABLE_SPRING" => "1",
        "SECRET_KEY_BASE" => "production-boot-test",
        "DATABASE_URL" => "postgresql://localhost/nonexistent",
        "MEMCACHE_URL" => "localhost:11211"
      },
      RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner",
      'abort "unexpected decidim metagem" if Gem.loaded_specs.key?("decidim")'
    )

    expect(status).to be_success, output
  end

  it "points the upgrade to the full Decidim mode" do
    output, status = Open3.capture2e(
      { "RUBYLIB" => nil, "DISABLE_SPRING" => "1" },
      RbConfig.ruby, Rails.root.join("bin/rails").to_s, "decidim:upgrade"
    )

    expect(status).not_to be_success
    expect(output).to include("bin/full_decidim decidim:upgrade")
  end

  it "refuses to run tasks when the metagem is available but its modules are not loaded" do
    output, status = Open3.capture2e(
      { "RUBYLIB" => nil, "DISABLE_SPRING" => "1", "BUNDLE_WITH" => "full_decidim", "RAILS_GROUPS" => nil },
      RbConfig.ruby, Rails.root.join("bin/rails").to_s, "-T"
    )

    expect(status).not_to be_success
    expect(output).to include("Run full-module tasks through `bin/full_decidim`")
  end
end
