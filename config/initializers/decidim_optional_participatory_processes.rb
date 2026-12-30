# frozen_string_literal: true

module SgePlus
  module HeroCellWithoutParticipatoryProcesses
    private

    def cta_button_path
      return super if model.settings.cta_button_path.present? || defined?(Decidim::ParticipatoryProcesses)
      return decidim.account_path if current_user
      return decidim.new_user_registration_path if current_organization.sign_up_enabled?

      decidim.new_user_session_path
    end
  end

  module MenuHelperWithoutParticipatoryProcesses
    def menu_highlighted_participatory_process
      super if defined?(Decidim::ParticipatoryProcesses)
    end
  end
end

Rails.application.config.to_prepare do
  Decidim::ContentBlocks::HeroCell.prepend(SgePlus::HeroCellWithoutParticipatoryProcesses)
  Decidim::MenuHelper.prepend(SgePlus::MenuHelperWithoutParticipatoryProcesses)
end
