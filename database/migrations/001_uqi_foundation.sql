-- UQI foundation schema. Review and apply only to the explicitly selected UQI Supabase project.
create extension if not exists pgcrypto;
create schema if not exists uqi;

create type uqi.question_status as enum ('draft','pending_review','verified','approved','rejected','needs_update');
create type uqi.question_type as enum ('multiple_choice','true_false','short_answer','logic_puzzle');
create type uqi.review_decision as enum ('approve','reject','request_changes');

create table uqi.categories (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code in ('culture','islamic','football','puzzles','science')),
  name_ar text not null,
  name_en text not null,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table uqi.questions (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references uqi.categories(id),
  subcategory text,
  question_type uqi.question_type not null,
  difficulty smallint not null check (difficulty between 1 and 5),
  language text not null check (language in ('ar','en')),
  question_text text not null check (length(trim(question_text)) >= 8),
  correct_answer text not null,
  explanation text,
  status uqi.question_status not null default 'draft',
  exact_hash bytea,
  semantic_fingerprint text,
  content_version integer not null default 1 check (content_version > 0),
  generated_by text,
  verified_at timestamptz,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index questions_feed_idx on uqi.questions(category_id, difficulty, language, id) where status = 'approved';
create index questions_status_idx on uqi.questions(status, created_at desc);
create index questions_exact_hash_idx on uqi.questions(exact_hash) where exact_hash is not null;

create table uqi.question_translations (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  language text not null check (language in ('ar','en')),
  question_text text not null,
  correct_answer text not null,
  explanation text,
  unique(question_id, language)
);

create table uqi.question_options (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  option_order smallint not null check (option_order between 1 and 4),
  option_text text not null,
  is_correct boolean not null default false,
  unique(question_id, option_order),
  unique(question_id, option_text)
);
create unique index one_correct_option_per_question on uqi.question_options(question_id) where is_correct;

create table uqi.question_hints (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  hint_order smallint not null check (hint_order between 1 and 3),
  hint_text text not null,
  unique(question_id, hint_order)
);

create table uqi.question_sources (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  source_title text not null,
  source_url text,
  publisher text,
  source_type text not null check (source_type in ('official','academic','primary_text','reference','other')),
  accessed_at timestamptz,
  published_at timestamptz,
  evidence_excerpt text,
  reliability_note text,
  created_at timestamptz not null default now()
);

create table uqi.verification_runs (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  verifier_name text not null,
  verdict text not null check (verdict in ('pass','fail','uncertain')),
  confidence numeric(5,4) check (confidence between 0 and 1),
  findings jsonb not null default '{}'::jsonb,
  checked_at timestamptz not null default now()
);

create table uqi.question_reviews (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  reviewer_id uuid not null references auth.users(id),
  decision uqi.review_decision not null,
  notes text,
  created_at timestamptz not null default now()
);

create table uqi.generation_batches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category_id uuid references uqi.categories(id),
  target_count integer not null check (target_count > 0),
  generated_count integer not null default 0 check (generated_count >= 0),
  approved_count integer not null default 0 check (approved_count >= 0),
  failed_count integer not null default 0 check (failed_count >= 0),
  configuration jsonb not null default '{}'::jsonb,
  status text not null default 'queued' check (status in ('queued','running','paused','completed','failed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table uqi.generation_jobs (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references uqi.generation_batches(id) on delete cascade,
  idempotency_key text not null unique,
  status text not null default 'queued' check (status in ('queued','running','succeeded','failed','retrying')),
  attempts smallint not null default 0,
  error_code text,
  result_question_id uuid references uqi.questions(id),
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now()
);

create table uqi.game_integrations (
  id uuid primary key default gen_random_uuid(),
  game_key text not null unique,
  display_name text not null,
  active boolean not null default true,
  allowed_categories text[] not null default array['culture','islamic','football','puzzles','science'],
  created_at timestamptz not null default now()
);

create table uqi.question_analytics (
  id bigint generated always as identity primary key,
  question_id uuid not null references uqi.questions(id),
  game_key text not null references uqi.game_integrations(game_key),
  attempts integer not null default 0,
  correct_count integer not null default 0,
  hint_1_count integer not null default 0,
  hint_2_count integer not null default 0,
  hint_3_count integer not null default 0,
  avg_response_ms integer,
  measured_on date not null default current_date,
  unique(question_id, game_key, measured_on),
  check (correct_count <= attempts)
);

create table uqi.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id),
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

insert into uqi.categories(code,name_ar,name_en) values
 ('culture','ثقافة عامة','Culture'),
 ('islamic','علوم إسلامية','Islamic Studies'),
 ('football','كرة القدم','Football'),
 ('puzzles','ألغاز وذكاء','Puzzles & Logic'),
 ('science','علوم وتكنولوجيا','Science & Technology')
on conflict (code) do nothing;

-- Private schema: do not expose tables directly to anon/authenticated clients.
revoke all on schema uqi from public, anon, authenticated;
grant usage on schema uqi to service_role;

do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname='uqi' loop
    execute format('alter table uqi.%I enable row level security', t.tablename);
    execute format('revoke all on table uqi.%I from public, anon, authenticated', t.tablename);
    execute format('grant all on table uqi.%I to service_role', t.tablename);
  end loop;
end $$;

grant usage, select on all sequences in schema uqi to service_role;
alter default privileges in schema uqi revoke all on tables from public, anon, authenticated;
alter default privileges in schema uqi grant all on tables to service_role;
