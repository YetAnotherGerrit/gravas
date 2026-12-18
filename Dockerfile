# syntax=docker/dockerfile:1.7
# Gravas production image: Vue build + Rails API served by Thruster/Puma.
#
#   docker build -t gravas .
#
# One image, three roles (see deploy/compose.yaml):
#   web:     default CMD (Thruster on :8080 -> Puma on :3000)
#   jobs:    bin/jobs
#   migrate: bin/rails db:prepare

ARG RUBY_VERSION=3.4.13
ARG NODE_VERSION=22

# --- 1. Frontend build ---------------------------------------------------------
FROM --platform=$BUILDPLATFORM node:${NODE_VERSION}-slim AS frontend
WORKDIR /frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

# --- 2. Ruby base ----------------------------------------------------------------
FROM ruby:${RUBY_VERSION}-slim AS base
WORKDIR /rails
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y libjemalloc2 libpq5 && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/archives
ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test \
    LD_PRELOAD=/usr/local/lib/libjemalloc.so

# --- 3. Gems + app -----------------------------------------------------------------
FROM base AS build
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/archives
COPY backend/Gemfile backend/Gemfile.lock backend/.ruby-version ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile -j 1 --gemfile
COPY backend/ ./
RUN rm -rf vendor/bundle tmp/* log/* spec && \
    bundle exec bootsnap precompile -j 1 app/ lib/
# Hashed assets go to public/ (immutable caching); index.html stays outside public/.
COPY --from=frontend /frontend/dist/ public/
RUN mkdir -p spa && mv public/index.html spa/index.html

# --- 4. Runtime ------------------------------------------------------------------
FROM base
ARG GRAVAS_VERSION=dev
LABEL org.opencontainers.image.title="Gravas" \
      org.opencontainers.image.description="Pairwise issue ranking for FOSS maintainers" \
      org.opencontainers.image.source="https://github.com/YetAnotherGerrit/gravas" \
      org.opencontainers.image.licenses="AGPL-3.0-only" \
      org.opencontainers.image.version="${GRAVAS_VERSION}"
ENV GRAVAS_VERSION=${GRAVAS_VERSION} \
    HTTP_PORT=8080 \
    TARGET_PORT=3000

RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails
RUN mkdir -p tmp log && chown -R rails:rails tmp log
USER 1000:1000

ENTRYPOINT ["/rails/bin/docker-entrypoint"]
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=60s --retries=3 CMD ["/rails/bin/healthcheck"]
CMD ["./bin/thrust", "./bin/rails", "server"]
