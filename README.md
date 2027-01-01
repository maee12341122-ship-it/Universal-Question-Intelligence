# Universal Question Intelligence (UQI)

A multi-game question content platform for culture, Islamic studies, football, puzzles and science. Target: 100,000 approved questions, Arabic/English, five difficulty levels, three progressive hints, traceable sources, review workflow and game integrations.

## Current status

Phase 1 foundation: PostgreSQL migration, minimal HTTP API, responsive admin starter, validation utilities and automated tests. Supabase and AI provider integration are intentionally pending confirmation of a dedicated project and provider credentials. No claim is made that 100,000 questions are already available.

## Requirements

- Node.js 22+
- Dedicated Supabase project (avoid reusing a game database without explicit approval)

## Local checks

```bash
npm test
npm run check
npm run start:api
```

API health: GET http://127.0.0.1:8080/health  
Admin starter: apps/admin-dashboard/index.html

## Security

Never commit secrets. Public database roles receive no direct access to UQI tables. Privileged database operations belong on a server-side API with explicit authorization. Review migration before applying.

## Content lifecycle

draft -> pending_review -> verified -> approved

Rejected or stale questions are never served to games. Verification is distinct from editorial approval. Religious and disputed claims require qualified human review.

## Planned phases

1. Foundation and database isolation.
2. Domain-specific generation adapters.
3. Evidence/source verification and reviewer workflow.
4. Exact and semantic duplicate detection.
5. Admin dashboard and operational controls.
6. Flutter SDK and game integrations.
7. Load, security, recovery and quality evaluation.
8. Controlled production batches toward 100,000 approved items.
