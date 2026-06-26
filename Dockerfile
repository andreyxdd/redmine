FROM ruby:3.3-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential curl fonts-dejavu-core ghostscript git imagemagick \
    libsqlite3-dev sqlite3 \
    && sed -i 's/rights="none" pattern="PDF"/rights="read|write" pattern="PDF"/' /etc/ImageMagick-6/policy.xml \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY Gemfile ./
COPY config/database.yml.docker config/database.yml
RUN bundle install --jobs 4
COPY . .
RUN mkdir -p tmp log db/files
ENTRYPOINT ["./scripts/docker-entrypoint.sh"]
CMD ["./scripts/docker-test.sh"]
