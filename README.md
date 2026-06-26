# Redmine API rate limiting (TaxDome / #43881)

Hi — branch `feature/api-rate-limiting` off Redmine **6.1.2**. I only did the rate-limiting slice of [#43881](https://www.redmine.org/issues/43881): return HTTP 429 when the REST API gets hammered. Token expiry, scopes, audit logging, and the rest of that issue are untouched.

## Approach

`before_action` on JSON/XML API requests → sliding-window counter in Rails cache → 429 with `Retry-After` and `X-RateLimit-*` when over limit. Valid API token = its own bucket; missing or fake keys share the client IP bucket. Admin toggles under **Settings → API** (defaults: 60 req / 60s).

## How it works

After `user_setup`, `enforce_api_rate_limit` calls `Redmine::ApiRateLimiter.check`. The limiter blends current + previous window counts (sliding window, not a hard per-minute reset). Over max → 429 + headers; otherwise the request proceeds. Code: `lib/redmine/api_rate_limiter.rb`, hook in `application_controller.rb`, settings in `config/settings.yml` + `_api.html.erb`, cache config `redmine_api_rate_limit_cache_store` in `application.rb`.

## Assumptions

- JSON/XML API routes only (`api_request?`), not HTML UI.
- Invalid keys bucket by IP (abuse prevention).
- Default `MemoryStore` is per-process; production needs shared cache (memcached/Redis).
- Docker is the supported verify path; 6.1.2 settings form (`tab => 'api'`, no webhooks row).

## Done / deferred / limits

**Done:** 429, per-token/IP limits, admin settings, unit + integration tests, Docker harness.

**Deferred:** token expiry, scopes, audit trail, CORS, per-endpoint limits, Rack plugins.

**Limits:** sliding window is approximate (not token-bucket); one limit per token/IP across all API paths; multi-worker needs shared cache.

## Clone, install, migrate, verify

```bash
git clone -b feature/api-rate-limiting https://github.com/andreyxdd/redmine.git
cd redmine
docker compose build test && docker compose run --rm test
```

`docker compose run` uses `scripts/docker-entrypoint.sh` → copies sqlite config + `rake db:migrate`, then full suite (expect 0 failures).

Optional live 429: `docker compose up -d app`, then `./scripts/docker-enable-rate-limit.sh && ./scripts/docker-verify-rate-limit.sh`. **After app restart, re-run the enable script** — `MemoryStore` counters are in-process.

Workflow/tools detail: `doc/ai-workflow/rate-limiting.md`.

## Files changed (whole branch)

| Path | Change |
|------|--------|
| `lib/redmine/api_rate_limiter.rb` | New limiter |
| `app/controllers/application_controller.rb` | Hook + bucket key |
| `app/views/settings/_api.html.erb` | Admin fieldset |
| `config/settings.yml`, `config/locales/en.yml` | Settings + labels |
| `config/application.rb` | Cache store config |
| `test/unit/lib/redmine/api_rate_limiter_test.rb` | Unit tests |
| `test/integration/api_test/rate_limiting_test.rb` | Integration tests |
| `Dockerfile`, `docker-compose.yml`, `.dockerignore`, `config/database.yml.docker` | Docker image/compose |
| `scripts/docker-*.sh` | Entrypoint, test runner, optional smoke |
| `README.md`, `doc/ai-workflow/rate-limiting.md` | This brief + workflow notes |
