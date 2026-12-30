FROM ruby:3.3.14-trixie

ENV HOME=/var/www
ENV APP_HOME=$HOME/sge_plus

# Force Madrid's timezone
ENV TZ=Europe/Madrid
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# Install system dependencies
RUN apt -qq update && apt upgrade -y
RUN apt -qq install -y \
    build-essential \
    graphviz \
    imagemagick \
    libicu-dev \
    libpq-dev \
    gettext-base \
    tzdata \
    vim \
    locales \
    p7zip \
    ca-certificates \
    curl \
    cron \
    python3 \
    git \
    icu-devtools \
    zlib1g-dev \
    # required by wkhtmltopdf
    xfonts-base \
    xfonts-75dpi \
    fontconfig \
    libjpeg62-turbo \
    libxrender1 \
    xfonts-encodings \
    xfonts-utils \
    libx11-6 \
    libxext6 \
    && apt install -y --no-install-recommends libjemalloc2

ENV LD_PRELOAD=/usr/lib/x86_64-linux-gnu/libjemalloc.so.2
ENV MALLOC_CONF='dirty_decay_ms:1000,narenas:2,background_thread:true'

# Install wkhtmltopdf
RUN curl -L -o wkhtmltox.deb https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-2/wkhtmltox_0.12.6.1-2.bullseye_amd64.deb \
    && dpkg -i wkhtmltox.deb || true \
    && apt install -f -y \
    && rm wkhtmltox.deb

# Define volumes
VOLUME $APP_HOME/log

##############################
# Update Ruby ecosystem
##############################
RUN gem update --system 3.3.22 && update_rubygems
RUN gem install bundler:2.6.8 \
 && gem install stringio:3.1.7

##############################
# Install NodeJs & Yarn
##############################
ENV NODE_VERSION=22.14.0
RUN apt update
RUN apt -y install curl gnupg
RUN curl -fsSL https://deb.nodesource.com/node_22.x/pool/main/n/nodejs/nodejs_${NODE_VERSION}-1nodesource1_amd64.deb -o nodejs_${NODE_VERSION}.deb \
 && dpkg -i nodejs_${NODE_VERSION}.deb \
 && rm nodejs_${NODE_VERSION}.deb
RUN npm -v
RUN npm install -g yarn

##############################
# Prepare working directory & other configurations
##############################

# Create app dir
RUN mkdir -p $APP_HOME
RUN mkdir -p $APP_HOME/tmp

WORKDIR $APP_HOME
RUN chown -R www-data:www-data $HOME
RUN chown -R www-data:www-data $APP_HOME
RUN chown -R www-data:www-data /var/www/.npm

##############################
# Copy app code into docker image
##############################
ADD . $APP_HOME
RUN rm -Rf tmp/*
RUN chown -R www-data:www-data $APP_HOME

USER www-data
ENV RAILS_ENV=production
WORKDIR $APP_HOME

##############################
# Install Node dependencies
##############################
RUN rm -Rf node_modules/ && npm cache clean --force

RUN npm install

# ##############################
# # Install Bundler dependencies
# ##############################

# ADD Gemfile Gemfile
# ADD Gemfile.lock Gemfile.lock

RUN cp docker/example.env .env
RUN cp config/puma.example.rb config/puma.rb
RUN bundle config --without development test \
 && bundle config set deployment 'true' \
 && BUNDLE_WITH=full_decidim bundle install --jobs=10

# ##############################
# # Build app
# ##############################
# Assets and API docs are built without the optional `full_decidim` group, so
# they only include the Decidim modules declared in the Gemfile.
ENV DISABLE_SPRING=1
RUN RAILS_ENV=production SECRET_KEY_BASE=WHATEVER DATABASE_URL=postgresql://localhost/dummy DOCKER=1 bundle exec rake shakapacker:clobber shakapacker:compile
# API docs (/api/docs) are static files generated from the GraphQL schema, so
# they are built into the image: every container that serves them has them.
RUN RAILS_ENV=production SECRET_KEY_BASE=WHATEVER DATABASE_URL=postgresql://localhost/dummy DOCKER=1 bundle exec rake decidim_api:generate_docs

# make sure nothing gets leacked
RUN rm .env && touch .env

# Add a tmp folder for pids
RUN mkdir -p tmp/pids

##############################
# Clean up APT and bundler when done.
##############################
USER root
# clean caches
RUN apt clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# remove compilation tools
RUN apt -y remove build-essential libpq-dev libicu-dev curl python3 git icu-devtools zlib1g-dev

USER www-data

##############################
# RUN image as www-data
##############################
#################RUN chown -R www-data:www-data $APP_HOME
USER www-data
WORKDIR $APP_HOME

# Print the UID and GID (only one CMD is allowed in a Dockerfile, it executes when the container starts)
CMD ["sh", "-c", "echo 'Inside Container:' && echo 'User: `$(whoami)` UID: `$(id -u)` GID: `$(id -g)`'"]
