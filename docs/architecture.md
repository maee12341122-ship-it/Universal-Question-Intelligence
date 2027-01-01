# Architecture and delivery gates

## Services
- API: stateless Node.js service; privileged database access is server-side.
- Admin: web dashboard; authenticate reviewers and administrators before enabling mutations.
- Database: dedicated Supabase project, isolated uqi schema, RLS enabled and no direct client grants.
- Generators: domain-specific adapters with replaceable providers/models.
- Verification: evidence collection, source freshness, deterministic checks and human review gates.
- Duplicate detection: normalized exact hashes first; semantic similarity is a review signal.

## Approval invariants
1. Only approved questions may be served to games.
2. Approved factual questions require source evidence.
3. Disputed religious rulings require qualified human review.
4. Time-sensitive sports facts carry an as-of timestamp.
5. Every multiple-choice question has exactly one correct option.
6. Exactly three non-empty hints are required.
7. Generation jobs are idempotent and retry-safe.

## Scale strategy
Use small batches, queue workers, bounded concurrency, exponential backoff, idempotency keys, indexes and cursor pagination. Never generate 100k records in one request.

## Quality gates
Measure factual correctness against adjudicated samples, source coverage, duplicate precision/recall, ambiguity, hint leakage, translation consistency and difficulty calibration. Model confidence is not factual evidence.
