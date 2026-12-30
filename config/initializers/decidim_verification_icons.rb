# frozen_string_literal: true

# The CSV census workflow uses this icon, but Decidim registers it in the optional meetings engine.
Rails.application.config.after_initialize do
  unless Decidim.icons.all.has_key?("community-line")
    Decidim.icons.register(name: "community-line", icon: "community-line", category: "system", description: "", engine: :verifications)
  end
end
