# frozen_string_literal: true

require "decidim/dev"
require "uri"

ENV["ENGINE_ROOT"] = File.dirname(__dir__)

Decidim::Dev.dummy_app_path = File.expand_path(File.join(__dir__, "decidim_dummy_app"))

require "decidim/dev/test/base_spec_helper"
require "capybara/selenium/driver_specializations/chrome_driver"

RSpec.configure do |config|
  config.before(:each, type: :system) do
    allow(Decidim::Valid).to receive(:admin_certificate_login_required).and_return(false)
  end
end

module Chrome158StorageResetCompatibility
  def reset!
    return super unless @browser

    url = current_url
    origin = URI.parse(url).origin if url&.match?(%r{\Ahttps?://})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => e
    # Capybara 3.40 clears browser data with origin "*", which Chrome 158 rejects.
    raise unless e.message.include?("* is not a valid URL")

    execute_cdp("Network.clearBrowserCookies")
    if origin && clear_all_storage?
      execute_cdp("Storage.clearDataForOrigin", origin:, storageTypes: "local_storage")
    end
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(Chrome158StorageResetCompatibility)
