# frozen_string_literal: true

source "https://rubygems.org"

ruby RUBY_VERSION

DECIDIM_VERSION = "0.31.9"

gem "decidim", DECIDIM_VERSION
gem "decidim-core", DECIDIM_VERSION
# gem "decidim-ai", DECIDIM_VERSION
# gem "decidim-conferences", DECIDIM_VERSION
# gem "decidim-design", DECIDIM_VERSION
gem "decidim-signature_collection", path: "./decidim-signature_collection"
# gem "decidim-templates", DECIDIM_VERSION

gem "decidim-cdtb", "~> 0.5.5"
gem "decidim-idcat_mobil", git: "https://github.com/gencat/decidim-module-idcat_mobil", branch: "feat/with_certificate"

gem "bootsnap", "~> 1.7"
gem "puma", ">= 6.3.1"

gem "deface", "~> 1.9.0"

# https://github.com/bkeepers/dotenv
gem "dotenv", "~> 3.2.0"

gem "solid_queue", ">= 1.2.0"

# Active Storage service for Amazon S3
gem "aws-sdk-s3", "~> 1.0", require: false

# Memcached client for Ruby. It is used by Rails to cache data in Memcached.
gem "dalli", "~> 5.0.5"

# for monitoring
gem "prometheus_exporter", "~> 2.3.1"

group :development, :test do
  gem "byebug", "~> 11.0", platform: :mri

  gem "brakeman", "~> 7.0"
  gem "decidim-dev", DECIDIM_VERSION
  gem "net-imap", "~> 0.5.0"
  gem "net-pop", "~> 0.1.1"
  # Set faker in order to fix db:seeds
  gem "faker", "~> 3.8.0"
  gem "selenium-webdriver", "~> 4.35.0"
end

group :development do
  gem "letter_opener_web", "~> 2.0"
  gem "listen", "~> 3.1"
  gem "web-console", "~> 4.2"
end
