# UQI API deployment

## Container

Build and run locally:

```bash
docker build -t uqi-api .
docker run --rm -p 8080:8080 \
  -e SUPABASE_URL=https://tvcxlktwbfcprbiyvink.supabase.co \
  -e SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_key \
  -e SUPABASE_SECRET_KEY=your_server_only_secret \
  -e API_ADMIN_KEY=use_a_long_random_value \
  uqi-api
``

Open `/health` for process health, `/api/v1/health/ready` for database readiness, and `/admin` for the reviewer dashboard.

## Required Supabase setting

The database schema is `uqi`. In the Supabase project dashboard, open **Integrations → Data API → Exposed schemas** and add `uqi`. Do not grant table or function privileges to `anon` or `authenticated`. Current grants intentionally permit schema usage only; table and routine permissions remain server-only. Recheck the permissions after changing the exposed schemas.

## Server environment

Set these variables in the hosting provider's encrypted environment-variable settings:

- `SUPABASE_URL`: project URL.
- `SUPABASE_PUBLISHABLE_KEY`: public publishable key, used only to validate reviewer Auth sessions.
- `SUPABASE_SECRET_KEY`: server-only Supabase secret key. It bypasses RLS and must never enter browser/mobile builds, Git commits, build logs, or screenshots.
- `API_ADMIN_KEY`: long random administrative credential used only for registering game integrations.
- `HOST=0.0.0.0` and the hosting provider's `PORT`.
- `ALLOWED_ORIGINS`: required only when serving the dashboard from a different origin. When the dashboard is served from this same API host at `/admin`, no cross-origin API call is needed.

Use HTTPS. Do not enable proxy-derived client IP processing unless the hosting provider sanitizes forwarding headers. Add gateway-level distributed rate limiting before a multi-instance production deployment; the in-process limiter is only a basic safety layer.

## Game-client security boundary

A game API key embedded in an APK/IPA is extractable. Treat it as a public app identifier, not a confidential secret. The question feed therefore omits correct answers and provides a short-lived, one-use ticket for each delivered question; the server consumes that ticket before checking one answer. This blocks replay of the same ticket, but it does not by itself authenticate a real player or prevent a modified app from requesting new tickets. Before using answer results for valuable XP, coins, prizes or purchases, add per-player authentication and platform attestation (for example, Play Integrity/App Attest via a verified server-side integration), plus distributed rate limits and abuse monitoring. Do not award valuable economy items based only on client-reported correctness, hint count or response time.

## Reviewer onboarding

1. Create the reviewer account under Supabase **Authentication → Users**.
2. Copy that user's UUID.
3. In the SQL Editor, insert a reviewer profile, assigning only categories the person is qualified to review. Example:

```sql
insert into uqi.reviewer_profiles
  (user_id, display_name, expertise_categories, is_qualified)
values
  ('AUTH_USER_UUID', 'Reviewer name', array['culture','science','puzzles'], true);
``

For Islamic questions, only add `islamic` or `islamic_studies` for a genuinely qualified reviewer. The database separately requires primary-text or academic/official evidence and checks the reviewer category.

## Current deployment boundary

The repository now contains the API, reviewer dashboard and Docker image definition. The service is not deployed to a public hosting provider yet, and no server-only Supabase secret or AI-provider credential has been configured. A green GitHub Actions run verifies tests and source syntax; it does not constitute a live deployment or production load test.
