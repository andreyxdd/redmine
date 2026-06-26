# How I built the rate limiter (AI workflow)

Short notes on tools and process for the TaxDome deliverable — not a substitute for `README.md` (start there for verify steps).

## Tools

**Cursor** (agent-assisted coding) and **Docker Compose** for every Ruby/Rails command — no host `bundle exec`.

## Workflow

Read [#43881](https://www.redmine.org/issues/43881) → unit tests for counter math → `ApiRateLimiter` + controller hook → admin settings on 6.1.2 → integration tests for 429 → Docker full suite → docs.

## Design choices

**Sliding window** — fixed per-minute reset lets you burst 60 req at :59 and another 60 at :00. I weight current + previous window counts instead. More code than fixed-window, nicer boundary behavior.

**Configurable cache store** — same idea as Redmine's search cache knob. Default in-memory for zero extra deps; production should set `redmine_api_rate_limit_cache_store` to memcached/Redis.

**No Rack::Attack** — would add a dependency and sit outside Redmine's settings UI.

**Token or IP bucket** — only keys that exist in `tokens` get their own quota; garbage keys fall back to IP.

## Out of scope

Token expiry, OAuth scopes, audit logs, CORS, per-route limits — parent issue material, not this branch.
