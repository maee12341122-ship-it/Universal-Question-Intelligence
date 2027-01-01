# Universal Question Intelligence (UQI)

UQI is a central question-content service for multiple games. It owns the content lifecycle (draft → review → verification → approval → controlled distribution) while each game keeps its own players, progress, XP, coins, purchases and account data.

## Live Supabase project

- Project: `universal-question-intelligence`
- Project ref: `tvcxlktwbfcprbiyvink`
- Region: `ap-south-1` (Mumbai)
- API URL: `https://tvcxlktwbfcprbiyvink.supabase.co`
- Private database schema: `uqi`

## Implemented foundation

- Dedicated Supabase project and private `uqi` schema.
- Question, option, hint, source, verification, reviewer, generation, integration and analytics tables.
- Five explicit difficulty rubrics plus observed-outcome calibration fields.
- Server-only publishing gate: direct status changes to `approved` are blocked; `uqi.publish_question()` requires evidence, a passing verification run, difficulty assessment and human approval.
- Islamic-category questions require primary-text/academic/official evidence and a qualified reviewer profile.
- Football questions require an `as_of_at` timestamp.
- Arabic text normalization, exact fingerprints and trigram near-duplicate screening.
- Server-side game API keys stored as SHA-256 hashes; game feeds omit answer keys.
- Atomic aggregate analytics and adaptive difficulty progression helpers.
- Local validation API, readiness check, question feed, answer-check and admin game-registration routes.

## Local checks

Node.js 22+ is required.

```bash
npm test
npm run check
npm run start:api
```

## API configuration

Copy `.env.example` to `.env` and set `SUPABASE_SECRET_KEY` and a long random `API_ADMIN_KEY` in the trusted server environment only. Do not place either secret in Flutter, browser code, or GitHub.

Before the Node API can query the private schema through PostgREST, add `uqi` to the project's **Data API → Exposed schemas** setting. The migration grants only schema usage to `anon`/`authenticated`; it grants them no table or function privileges. The `service_role` server credential has the required privileges. Verify that anonymous and authenticated table reads remain denied after changing API settings.

The Node API is not yet deployed to a hosting provider. Run it behind HTTPS and a trusted reverse proxy; set `TRUST_PROXY=true` only when the proxy sanitizes `X-Forwarded-For`. The in-process rate limiter is a development guard; production multi-instance deployments must also enforce distributed rate limits at the gateway.

## Question quality policy

An AI-generated draft is not a verified fact. Approved factual questions need clear wording and canonical answer; exactly four unique MCQ options and one correct option where applicable; three distinct progressive hints; an explanatory rationale; traceable source evidence; a passing verification run; a rubric-consistent difficulty assessment; human editorial approval; and duplicate/freshness screening.

Source verification is evidence-assisted and review-gated. A language model confidence score alone is never treated as evidence or as a substitute for a human reviewer.

## Difficulty progression

New players start at level 1. The recommended game-side policy evaluates a rolling five-answer window: raise one level at ≥80% correctness; lower one level at ≤40% correctness or three consecutive misses; otherwise hold. There are no multi-level jumps. Item difficulty is separately flagged for review after at least 30 observed attempts when its success rate sits outside the rubric band. Each game must retain its own per-player progress and apply the recommended level locally.

## Still required before production

- Add `uqi` to the project's Data API exposed-schema setting.
- Configure `SUPABASE_SECRET_KEY` and `API_ADMIN_KEY` in a Node hosting environment; deploy the API behind HTTPS.
- Create qualified reviewer accounts and profiles.
- Connect an AI provider using server-only credentials and build source retrieval/adjudication adapters; no provider key has been supplied yet, so live AI generation is not enabled.
- Complete security, load, backup/restore, abuse and game-integration tests against a deployed API.
- Run adjudicated pilot batches before scaling volume. The 100,000-item target is not an existing content count and must not be pursued at the expense of quality.

## Deployment package

The repository includes a production Node 22 Docker image. Run `docker build -t uqi-api .` and use `docs/deployment.md` for required server environment variables, private schema exposure, reviewer onboarding and security boundaries. The reviewer dashboard is served from the API host at `/admin` after deployment.
