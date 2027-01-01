-- UQI LIVE SCHEMA SNAPSHOT
-- Exported from production Supabase project tvcxlktwbfcprbiyvink on 2027-01-02.
-- This is a recovery snapshot, NOT a normal forward migration.
-- Test on a fresh Supabase project before relying on it for disaster recovery.
-- Supabase-managed auth/storage schemas and roles must already exist.
-- The private uqi schema must NOT be added to PostgREST exposed schemas.
-- Seed rows are in database/snapshots/uqi-live-seed-*.sql.

begin;

create schema if not exists uqi;
create schema if not exists extensions;
create extension if not exists pg_trgm with schema uqi;
create extension if not exists pgcrypto with schema extensions;

-- ENUM types
CREATE TYPE uqi.question_status AS ENUM ('draft', 'pending_review', 'verified', 'approved', 'rejected', 'needs_update');
CREATE TYPE uqi.question_type AS ENUM ('multiple_choice', 'true_false', 'short_answer', 'logic_puzzle');
CREATE TYPE uqi.review_decision AS ENUM ('approve', 'reject', 'request_changes');

-- Match the extension/operator lookup used by the live schema.
SET LOCAL search_path TO uqi, public, extensions, pg_catalog;

-- Tables
CREATE TABLE uqi.audit_logs (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  actor_id uuid,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text,
  details jsonb DEFAULT '{}'::jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.categories (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  code text NOT NULL,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.difficulty_rubrics (
  difficulty smallint NOT NULL,
  label_ar text NOT NULL,
  label_en text NOT NULL,
  description_ar text NOT NULL,
  min_reasoning_steps smallint NOT NULL,
  max_reasoning_steps smallint NOT NULL,
  target_success_min numeric(4,3) NOT NULL,
  target_success_max numeric(4,3) NOT NULL
);

CREATE TABLE uqi.game_api_keys (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_id uuid NOT NULL,
  key_prefix text NOT NULL,
  key_hash text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  expires_at timestamp with time zone,
  revoked_at timestamp with time zone,
  last_used_at timestamp with time zone,
  created_by uuid
);

CREATE TABLE uqi.game_catalog (
  game_code text NOT NULL,
  display_name_ar text NOT NULL,
  display_name_en text NOT NULL,
  target_stage_count integer DEFAULT 5000 NOT NULL,
  legacy_stage_count integer DEFAULT 1000 NOT NULL,
  target_audience text NOT NULL,
  default_language text DEFAULT 'ar'::text NOT NULL,
  active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.game_engine_catalog (
  game_code text NOT NULL,
  engine_code text NOT NULL,
  engine_mode text NOT NULL,
  sort_order smallint NOT NULL
);

CREATE TABLE uqi.game_hint_policies (
  game_code text NOT NULL,
  difficulty smallint NOT NULL,
  hint_order smallint NOT NULL,
  hint_kind text NOT NULL,
  billing_mode text NOT NULL,
  coin_cost integer DEFAULT 0 NOT NULL,
  enabled boolean DEFAULT true NOT NULL
);

CREATE TABLE uqi.game_integrations (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_key text NOT NULL,
  display_name text NOT NULL,
  active boolean DEFAULT true NOT NULL,
  allowed_categories text[] DEFAULT ARRAY['culture'::text, 'islamic'::text, 'football'::text, 'puzzles'::text, 'science'::text] NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  allowed_languages text[] DEFAULT ARRAY['ar'::text, 'en'::text] NOT NULL,
  rate_limit_per_minute integer DEFAULT 120 NOT NULL
);

CREATE TABLE uqi.game_stage_questions (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_code text NOT NULL,
  stage_id uuid NOT NULL,
  question_id uuid NOT NULL,
  slot_order smallint NOT NULL,
  interaction_mode text DEFAULT 'multiple_choice'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.game_stages (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_code text NOT NULL,
  world_id uuid NOT NULL,
  stage_number integer NOT NULL,
  stage_in_world smallint NOT NULL,
  target_difficulty smallint,
  difficulty_tier smallint NOT NULL,
  stage_status text DEFAULT 'planned'::text NOT NULL,
  required_questions smallint DEFAULT 1 NOT NULL,
  language text DEFAULT 'ar'::text NOT NULL,
  published_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  engine_code text,
  engine_mode text
);

CREATE TABLE uqi.game_worlds (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_code text NOT NULL,
  world_number smallint NOT NULL,
  title_ar text NOT NULL,
  title_en text NOT NULL,
  theme_code text NOT NULL,
  difficulty_tier smallint NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.generation_batches (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  name text NOT NULL,
  category_id uuid,
  target_count integer NOT NULL,
  generated_count integer DEFAULT 0 NOT NULL,
  approved_count integer DEFAULT 0 NOT NULL,
  failed_count integer DEFAULT 0 NOT NULL,
  configuration jsonb DEFAULT '{}'::jsonb NOT NULL,
  status text DEFAULT 'queued'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.generation_jobs (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  batch_id uuid NOT NULL,
  idempotency_key text NOT NULL,
  status text DEFAULT 'queued'::text NOT NULL,
  attempts smallint DEFAULT 0 NOT NULL,
  error_code text,
  result_question_id uuid,
  started_at timestamp with time zone,
  finished_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_analytics (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  question_id uuid NOT NULL,
  game_key text NOT NULL,
  attempts integer DEFAULT 0 NOT NULL,
  correct_count integer DEFAULT 0 NOT NULL,
  hint_1_count integer DEFAULT 0 NOT NULL,
  hint_2_count integer DEFAULT 0 NOT NULL,
  hint_3_count integer DEFAULT 0 NOT NULL,
  avg_response_ms integer,
  measured_on date DEFAULT CURRENT_DATE NOT NULL
);

CREATE TABLE uqi.question_answer_variants (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  answer_text text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_content_revisions (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  question_id uuid NOT NULL,
  content_version integer NOT NULL,
  snapshot jsonb NOT NULL,
  changed_by uuid,
  change_reason text,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_delivery_tickets (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  ticket_hash text NOT NULL,
  question_id uuid NOT NULL,
  game_key text NOT NULL,
  expires_at timestamp with time zone NOT NULL,
  consumed_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_difficulty_assessments (
  question_id uuid NOT NULL,
  assessed_difficulty smallint NOT NULL,
  reasoning_steps smallint NOT NULL,
  rationale text NOT NULL,
  assumed_knowledge text,
  estimated_success_rate numeric(4,3),
  observed_success_rate numeric(4,3),
  sample_size integer DEFAULT 0 NOT NULL,
  median_response_ms integer,
  calibration_status text DEFAULT 'initial'::text NOT NULL,
  assessed_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_hints (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  hint_order smallint NOT NULL,
  hint_text text NOT NULL,
  hint_payload jsonb DEFAULT '{}'::jsonb NOT NULL
);

CREATE TABLE uqi.question_options (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  option_order smallint NOT NULL,
  option_text text NOT NULL,
  is_correct boolean DEFAULT false NOT NULL
);

CREATE TABLE uqi.question_quality_checks (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  passed boolean NOT NULL,
  score numeric(4,3),
  checks jsonb DEFAULT '{}'::jsonb NOT NULL,
  errors jsonb DEFAULT '[]'::jsonb NOT NULL,
  checked_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_reviews (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  reviewer_id uuid NOT NULL,
  decision uqi.review_decision NOT NULL,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.question_sources (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  source_title text NOT NULL,
  source_url text,
  publisher text,
  source_type text NOT NULL,
  accessed_at timestamp with time zone,
  published_at timestamp with time zone,
  evidence_excerpt text,
  reliability_note text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  reliability_score numeric(3,2) DEFAULT 0.50 NOT NULL,
  source_checked_at timestamp with time zone
);

CREATE TABLE uqi.question_tag_links (
  question_id uuid NOT NULL,
  tag_id uuid NOT NULL
);

CREATE TABLE uqi.question_tags (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  tag text NOT NULL,
  language text NOT NULL
);

CREATE TABLE uqi.question_translations (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  language text NOT NULL,
  question_text text NOT NULL,
  correct_answer text NOT NULL,
  explanation text
);

CREATE TABLE uqi.questions (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  category_id uuid NOT NULL,
  subcategory text,
  question_type uqi.question_type NOT NULL,
  difficulty smallint NOT NULL,
  language text NOT NULL,
  question_text text NOT NULL,
  correct_answer text NOT NULL,
  explanation text,
  status uqi.question_status DEFAULT 'draft'::uqi.question_status NOT NULL,
  exact_hash bytea,
  semantic_fingerprint text,
  content_version integer DEFAULT 1 NOT NULL,
  generated_by text,
  verified_at timestamp with time zone,
  approved_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  as_of_at timestamp with time zone,
  valid_until timestamp with time zone,
  ambiguity_notes text,
  canonical_fact text,
  question_payload jsonb DEFAULT '{}'::jsonb NOT NULL,
  target_audience text DEFAULT 'general'::text NOT NULL,
  age_min smallint,
  age_max smallint,
  content_safety_status text DEFAULT 'unreviewed'::text NOT NULL,
  content_theme text,
  curriculum_tag text,
  is_sensitive boolean DEFAULT false NOT NULL,
  is_time_sensitive boolean DEFAULT false NOT NULL
);

CREATE TABLE uqi.reviewer_profiles (
  user_id uuid NOT NULL,
  display_name text,
  expertise_categories text[] DEFAULT '{}'::text[] NOT NULL,
  is_qualified boolean DEFAULT false NOT NULL,
  qualification_note text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.stage_attempt_results (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  ticket_id uuid NOT NULL,
  game_code text NOT NULL,
  stage_id uuid NOT NULL,
  question_id uuid NOT NULL,
  player_id uuid NOT NULL,
  is_correct boolean NOT NULL,
  attempt_number smallint NOT NULL,
  hint_order_used smallint DEFAULT 0 NOT NULL,
  response_ms integer,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.stage_attempt_tickets (
  ticket_id uuid DEFAULT gen_random_uuid() NOT NULL,
  game_code text NOT NULL,
  stage_id uuid NOT NULL,
  question_id uuid NOT NULL,
  player_id uuid NOT NULL,
  expires_at timestamp with time zone DEFAULT (now() + '00:20:00'::interval) NOT NULL,
  attempts_used smallint DEFAULT 0 NOT NULL,
  max_attempts smallint DEFAULT 3 NOT NULL,
  highest_hint_order smallint DEFAULT 0 NOT NULL,
  consumed_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.stage_hint_events (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  ticket_id uuid NOT NULL,
  player_id uuid NOT NULL,
  hint_order smallint NOT NULL,
  billing_mode text NOT NULL,
  coin_cost integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE uqi.verification_runs (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  question_id uuid NOT NULL,
  verifier_name text NOT NULL,
  verdict text NOT NULL,
  confidence numeric(5,4),
  findings jsonb DEFAULT '{}'::jsonb NOT NULL,
  checked_at timestamp with time zone DEFAULT now() NOT NULL,
  verifier_id uuid
);

-- Routines (private implementations first, public RPC facade second)
CREATE OR REPLACE FUNCTION uqi.consume_question_ticket(p_ticket_hash text, p_game_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'uqi', 'public', 'pg_catalog'
AS $function$
declare
  v_question_id uuid;
begin
  update uqi.question_delivery_tickets
    set consumed_at=now()
    where ticket_hash=p_ticket_hash
      and game_key=p_game_key
      and consumed_at is null
      and expires_at > now()
  returning question_id into v_question_id;

  if v_question_id is null then
    return jsonb_build_object('valid',false);
  end if;

  return jsonb_build_object('valid',true,'question_id',v_question_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.get_admin_overview()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'uqi', 'public', 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'questions_total', (select count(*) from uqi.questions),
    'questions_draft', (select count(*) from uqi.questions where status='draft'),
    'questions_pending_review', (select count(*) from uqi.questions where status='pending_review'),
    'questions_verified', (select count(*) from uqi.questions where status='verified'),
    'questions_approved', (select count(*) from uqi.questions where status='approved'),
    'questions_rejected', (select count(*) from uqi.questions where status='rejected'),
    'questions_needs_update', (select count(*) from uqi.questions where status='needs_update'),
    'games_active', (select count(*) from uqi.game_integrations where active),
    'attempts_total', coalesce((select sum(attempts) from uqi.question_analytics),0),
    'correct_total', coalesce((select sum(correct_count) from uqi.question_analytics),0)
  );
$function$
;
CREATE OR REPLACE FUNCTION uqi.guard_approved_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'uqi', 'public'
AS $function$
begin
  if new.status='approved'
     and (tg_op='INSERT' or old.status is distinct from 'approved')
     and current_setting('uqi.publish_gate',true) is distinct from 'passed' then
    raise exception 'Questions must pass uqi.publish_question before approval';
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.invalidate_approved_question_child_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
declare
  v_question_id uuid;
begin
  if tg_op='DELETE' then
    v_question_id := old.question_id;
  else
    v_question_id := new.question_id;
  end if;

  update uqi.questions
    set status='needs_update',
        approved_at=null,
        verified_at=null,
        updated_at=now()
    where id=v_question_id and status='approved';

  if tg_op='DELETE' then return old; else return new; end if;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.invalidate_approved_question_content()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
begin
  if old.status='approved' and (
    old.category_id is distinct from new.category_id
    or old.question_type is distinct from new.question_type
    or old.difficulty is distinct from new.difficulty
    or old.language is distinct from new.language
    or old.question_text is distinct from new.question_text
    or old.correct_answer is distinct from new.correct_answer
    or old.explanation is distinct from new.explanation
    or old.as_of_at is distinct from new.as_of_at
    or old.valid_until is distinct from new.valid_until
    or old.ambiguity_notes is distinct from new.ambiguity_notes
    or old.canonical_fact is distinct from new.canonical_fact
    or old.target_audience is distinct from new.target_audience
    or old.age_min is distinct from new.age_min
    or old.age_max is distinct from new.age_max
    or old.content_safety_status is distinct from new.content_safety_status
    or old.content_theme is distinct from new.content_theme
    or old.curriculum_tag is distinct from new.curriculum_tag
    or old.is_sensitive is distinct from new.is_sensitive
    or old.is_time_sensitive is distinct from new.is_time_sensitive
    or old.question_payload is distinct from new.question_payload
  ) then
    new.status := 'needs_update';
    new.approved_at := null;
    new.verified_at := null;
    new.updated_at := now();
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.normalize_question_text(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select regexp_replace(
    lower(
      translate(
        regexp_replace(coalesce(p_text,''), '[ًٌٍَُِّْٰـ]', '', 'g'),
        'أإآىة',
        'ااايه'
      )
    ),
    '[^[:alnum:]]+', '', 'g'
  );
$function$
;
CREATE OR REPLACE FUNCTION uqi.public_question_payload(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'uqi'
AS $function$
declare
  v_result jsonb;
begin
  if p_payload is null then return '{}'::jsonb; end if;

  if jsonb_typeof(p_payload)='object' then
    select coalesce(jsonb_object_agg(entry.key,uqi.public_question_payload(entry.value)),'{}'::jsonb)
      into v_result
    from jsonb_each(p_payload) entry
    where lower(entry.key) not in (
      'answer','correctanswer','correct_answer','solution','solutiontext',
      'solution_text','answer_key','answerkey','answerpayload','answer_payload',
      'is_correct','iscorrect','correctchoice','correct_choice',
      'correctindex','correct_index','correctindexes','correct_indexes',
      'correctindices','correct_indices','expectedanswer','expected_answer',
      'rightanswer','right_answer','correctorder','correct_order',
      'correctpairs','correct_pairs','targetanswer','target_answer'
    );
    return coalesce(v_result,'{}'::jsonb);
  elsif jsonb_typeof(p_payload)='array' then
    select coalesce(jsonb_agg(uqi.public_question_payload(value)),'[]'::jsonb)
      into v_result
    from jsonb_array_elements(p_payload);
    return v_result;
  end if;
  return p_payload;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.publish_game_stage(p_stage_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'uqi', 'public', 'pg_catalog'
AS $function$
declare
  v_stage uqi.game_stages%rowtype;
  v_count integer;
  v_distinct integer;
  v_bad integer;
begin
  select * into v_stage from uqi.game_stages where id=p_stage_id for update;
  if not found then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('stage_not_found'));
  end if;
  if v_stage.stage_status not in ('planned','draft','pending_review','published') then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('stage_status_not_publishable'));
  end if;

  select count(*),count(distinct question_id),
         count(*) filter (where q.status <> 'approved'
          or q.valid_until is not null and q.valid_until < now())
  into v_count,v_distinct,v_bad
  from uqi.game_stage_questions sq
  join uqi.questions q on q.id=sq.question_id
  where sq.stage_id=p_stage_id;

  if v_count < v_stage.required_questions then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('not_enough_questions'));
  end if;
  if v_count <> v_distinct then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('duplicate_questions_in_stage'));
  end if;
  if v_bad > 0 then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('unapproved_or_expired_questions'));
  end if;

  if v_stage.stage_status='published' then
    return jsonb_build_object('published',true,'alreadyPublished',true,'stage_id',p_stage_id,'question_count',v_count);
  end if;

  update uqi.game_stages
    set stage_status='published',published_at=now(),updated_at=now()
    where id=p_stage_id and stage_status in ('planned','draft','pending_review');

  if not found then
    return jsonb_build_object('published',false,'errors',jsonb_build_array('stage_publish_state_changed'));
  end if;
  return jsonb_build_object('published',true,'stage_id',p_stage_id,'question_count',v_count);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.publish_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'uqi', 'public', 'pg_catalog'
AS $function$
declare
  v_result jsonb;
  v_updated_at timestamptz;
begin
  select updated_at into v_updated_at
    from uqi.questions where id=p_question_id;
  if not found then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('question_not_found')));
  end if;

  v_result := uqi.validate_question_for_approval(p_question_id);
  if coalesce((v_result->>'valid')::boolean,false) is not true then
    return jsonb_build_object('published',false,'validation',v_result);
  end if;

  if not exists (
    select 1 from uqi.verification_runs
    where question_id=p_question_id and verdict='pass'
      and confidence >= 0.90 and checked_at >= v_updated_at
  ) then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('verification_is_stale_after_content_change')));
  end if;

  if not exists (
    select 1 from uqi.question_reviews
    where question_id=p_question_id and decision='approve'
      and created_at >= v_updated_at
  ) then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('human_review_is_stale_after_content_change')));
  end if;

  perform set_config('uqi.publish_gate','passed',true);
  update uqi.questions
    set status='approved', approved_at=now(), verified_at=now(), updated_at=now()
    where id=p_question_id;
  return jsonb_build_object('published',true,'question_id',p_question_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.record_question_attempt(p_question_id uuid, p_game_key text, p_is_correct boolean, p_hint_used smallint DEFAULT 0, p_response_ms integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'uqi', 'public', 'pg_catalog'
AS $function$
declare
  v_game uqi.game_integrations%rowtype;
  v_question uqi.questions%rowtype;
begin
  if p_hint_used not between 0 and 3 then
    raise exception 'hint_used must be between 0 and 3';
  end if;
  if p_response_ms is not null and p_response_ms < 0 then
    raise exception 'response_ms cannot be negative';
  end if;

  select * into v_game
  from uqi.game_integrations
  where game_key=p_game_key and active=true;
  if not found then
    raise exception 'game integration is inactive or unknown';
  end if;

  select * into v_question
  from uqi.questions
  where id=p_question_id and status='approved';
  if not found then
    raise exception 'question is not published';
  end if;

  if not (select code = any(v_game.allowed_categories) from uqi.categories where id=v_question.category_id) then
    raise exception 'game is not allowed to use this category';
  end if;
  if not (v_question.language = any(v_game.allowed_languages)) then
    raise exception 'game is not allowed to use this language';
  end if;

  insert into uqi.question_analytics(
    question_id, game_key, attempts, correct_count,
    hint_1_count, hint_2_count, hint_3_count, avg_response_ms, measured_on
  )
  values (
    p_question_id, p_game_key, 1, case when p_is_correct then 1 else 0 end,
    case when p_hint_used=1 then 1 else 0 end,
    case when p_hint_used=2 then 1 else 0 end,
    case when p_hint_used=3 then 1 else 0 end,
    p_response_ms, current_date
  )
  on conflict (question_id,game_key,measured_on) do update set
    attempts = uqi.question_analytics.attempts + 1,
    correct_count = uqi.question_analytics.correct_count + case when excluded.correct_count=1 then 1 else 0 end,
    hint_1_count = uqi.question_analytics.hint_1_count + excluded.hint_1_count,
    hint_2_count = uqi.question_analytics.hint_2_count + excluded.hint_2_count,
    hint_3_count = uqi.question_analytics.hint_3_count + excluded.hint_3_count,
    avg_response_ms = case
      when excluded.avg_response_ms is null then uqi.question_analytics.avg_response_ms
      when uqi.question_analytics.avg_response_ms is null then excluded.avg_response_ms
      else ((uqi.question_analytics.avg_response_ms * uqi.question_analytics.attempts) + excluded.avg_response_ms)
        / (uqi.question_analytics.attempts + 1)
    end;

  return jsonb_build_object('recorded',true);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.review_question(p_question_id uuid, p_reviewer_id uuid, p_decision uqi.review_decision, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
declare
  v_question uqi.questions%rowtype;
  v_category text;
  v_expertise text[];
  v_qualified boolean;
  v_verifier uuid;
  v_publication jsonb;
begin
  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('pending_review','verified','needs_update') then
    raise exception 'question_not_in_reviewable_state';
  end if;

  select code into v_category from uqi.categories where id=v_question.category_id and active=true;
  if v_category is null then raise exception 'question_category_inactive'; end if;

  select expertise_categories,is_qualified into v_expertise,v_qualified
  from uqi.reviewer_profiles where user_id=p_reviewer_id;
  if not found or v_qualified is not true then raise exception 'reviewer_not_qualified'; end if;

  if v_category='islamic' then
    if not (v_expertise && array['islamic','islamic_studies']) then
      raise exception 'islamic_reviewer_expertise_required';
    end if;
  elsif not (v_category=any(v_expertise) or 'all'=any(v_expertise)) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;

  if p_decision='approve' then
    select verifier_id into v_verifier
    from uqi.verification_runs
    where question_id=p_question_id and verdict='pass' and confidence>=0.90
    order by checked_at desc limit 1;
    if v_verifier is not null and v_verifier=p_reviewer_id then
      raise exception 'independent_reviewer_required';
    end if;
  end if;

  insert into uqi.question_reviews(question_id,reviewer_id,decision,notes)
  values(p_question_id,p_reviewer_id,p_decision,left(p_notes,2000));

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(p_reviewer_id,'question_reviewed','question',p_question_id::text,
    jsonb_build_object('decision',p_decision,'category',v_category));

  if p_decision='approve' then
    v_publication:=uqi.publish_question(p_question_id);
    return jsonb_build_object('review_recorded',true,'publication',v_publication);
  elsif p_decision='reject' then
    update uqi.questions set status='rejected',updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','rejected');
  else
    update uqi.questions set status='needs_update',updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','needs_update');
  end if;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.set_question_fingerprints()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
begin
  new.exact_hash := extensions.digest(uqi.normalize_question_text(new.question_text), 'sha256');
  new.updated_at := now();
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.strip_private_answer_fields(p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_result jsonb;
  v_key text;
  v_value jsonb;
  v_array jsonb;
begin
  if p_value is null then return null; end if;
  if jsonb_typeof(p_value)='object' then
    v_result:='{}'::jsonb;
    for v_key,v_value in select key,value from jsonb_each(p_value)
    loop
      if lower(v_key) not in (
        'answer','correctanswer','correct_answer','solution','answer_key',
        'iscorrect','is_correct','correctoption','correct_option',
        'answerindex','answer_index','canonicalanswer','canonical_answer'
      ) then
        v_result:=v_result||jsonb_build_object(v_key,uqi.strip_private_answer_fields(v_value));
      end if;
    end loop;
    return v_result;
  elsif jsonb_typeof(p_value)='array' then
    select coalesce(jsonb_agg(uqi.strip_private_answer_fields(value)),'[]'::jsonb)
      into v_array
      from jsonb_array_elements(p_value);
    return v_array;
  end if;
  return p_value;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.unpublish_stages_when_question_invalidated()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
begin
  if old.status='approved' and new.status is distinct from 'approved' then
    update uqi.game_stages s
      set stage_status='pending_review',
          published_at=null,
          updated_at=now()
    where s.stage_status='published'
      and exists (
        select 1 from uqi.game_stage_questions sq
        where sq.stage_id=s.id and sq.question_id=new.id
      );
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_assign_question_by_number(p_game_code text, p_stage_number integer, p_question_id uuid, p_slot_order smallint DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_stage_id uuid;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;

  select id into v_stage_id from uqi.game_stages
  where game_code=p_game_code and stage_number=p_stage_number;
  if v_stage_id is null then raise exception 'stage_not_found'; end if;

  return uqi.uqi_admin_assign_question_to_stage(
    v_stage_id,p_question_id,p_slot_order
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_assign_question_to_stage(p_stage_id uuid, p_question_id uuid, p_slot_order smallint DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_stage uqi.game_stages%rowtype;
  v_question uqi.questions%rowtype;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;

  select * into v_stage from uqi.game_stages
  where id=p_stage_id for update;
  if not found then raise exception 'stage_not_found'; end if;
  if v_stage.stage_status not in ('planned','draft','pending_review') then
    raise exception 'stage_not_editable';
  end if;

  select * into v_question from uqi.questions where id=p_question_id;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status<>'approved' then raise exception 'question_not_approved'; end if;

  insert into uqi.game_stage_questions(
    game_code,stage_id,question_id,slot_order,interaction_mode
  ) values(
    v_stage.game_code,v_stage.id,v_question.id,p_slot_order,v_stage.engine_mode
  );

  update uqi.game_stages
    set stage_status='pending_review',published_at=null,updated_at=now()
    where id=v_stage.id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(v_uid,'question_assigned_to_stage','game_stage',p_stage_id::text,
    jsonb_build_object('questionId',p_question_id,'slotOrder',p_slot_order,'gameCode',v_stage.game_code));

  return jsonb_build_object(
    'assigned',true,
    'stageId',p_stage_id,
    'questionId',p_question_id,
    'engine',v_stage.engine_code,
    'engineMode',v_stage.engine_mode
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_create_question(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_expertise text[];
  v_category_id uuid;
  v_question_id uuid;
  v_type text;
  v_difficulty smallint;
  v_audience text;
  v_safety text;
  v_item jsonb;
  v_source jsonb;
  v_assessment jsonb;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  select expertise_categories into v_expertise
  from uqi.reviewer_profiles
  where user_id=v_uid and is_qualified=true;
  if not found then raise exception 'reviewer_not_authorized'; end if;

  if jsonb_typeof(p_payload) <> 'object' then
    raise exception 'question_payload_must_be_object';
  end if;

  select id into v_category_id
  from uqi.categories
  where code=p_payload->>'category' and active=true;
  if v_category_id is null then raise exception 'active_category_required'; end if;

  v_type := coalesce(p_payload->>'questionType','multiple_choice');
  if v_type not in ('multiple_choice','true_false','short_answer','logic_puzzle') then
    raise exception 'unsupported_question_type';
  end if;
  v_difficulty := (p_payload->>'difficulty')::smallint;
  if v_difficulty not between 1 and 5 then raise exception 'difficulty_must_be_1_to_5'; end if;
  v_audience := coalesce(p_payload->>'targetAudience','general');
  if v_audience not in ('general','children','family') then raise exception 'invalid_target_audience'; end if;
  v_safety := coalesce(p_payload->>'contentSafetyStatus','unreviewed');
  if v_safety not in ('unreviewed','approved','blocked') then raise exception 'invalid_content_safety_status'; end if;

  if v_audience='children' and v_safety='approved'
    and not ('all'=any(v_expertise) or 'child_safety'=any(v_expertise)) then
    raise exception 'child_safety_reviewer_expertise_required';
  end if;

  insert into uqi.questions(
    category_id,subcategory,question_type,difficulty,language,question_text,
    correct_answer,explanation,status,generated_by,as_of_at,valid_until,
    ambiguity_notes,canonical_fact,question_payload,target_audience,
    age_min,age_max,content_safety_status,content_theme,curriculum_tag,
    is_sensitive,is_time_sensitive
  ) values (
    v_category_id,
    nullif(p_payload->>'subcategory',''),
    v_type::uqi.question_type,
    v_difficulty,
    coalesce(nullif(p_payload->>'language',''),'ar'),
    trim(coalesce(p_payload->>'questionText','')),
    trim(coalesce(p_payload->>'correctAnswer','')),
    nullif(trim(coalesce(p_payload->>'explanation','')),''),
    'draft',
    'reviewer_authored',
    nullif(p_payload->>'asOfAt','')::timestamptz,
    nullif(p_payload->>'validUntil','')::timestamptz,
    nullif(p_payload->>'ambiguityNotes',''),
    nullif(p_payload->>'canonicalFact',''),
    uqi.public_question_payload(coalesce(p_payload->'questionPayload','{}'::jsonb)),
    v_audience,
    nullif(p_payload->>'ageMin','')::smallint,
    nullif(p_payload->>'ageMax','')::smallint,
    v_safety,
    nullif(p_payload->>'contentTheme',''),
    nullif(p_payload->>'curriculumTag',''),
    coalesce((p_payload->>'isSensitive')::boolean,false),
    coalesce((p_payload->>'isTimeSensitive')::boolean,false)
  ) returning id into v_question_id;

  if jsonb_typeof(p_payload->'options')='array' then
    for v_item in select value from jsonb_array_elements(p_payload->'options')
    loop
      insert into uqi.question_options(question_id,option_order,option_text,is_correct)
      values(
        v_question_id,
        (v_item->>'order')::smallint,
        trim(coalesce(v_item->>'text','')),
        coalesce((v_item->>'isCorrect')::boolean,false)
      );
    end loop;
  end if;

  if jsonb_typeof(p_payload->'hints')='array' then
    for v_item in select value from jsonb_array_elements(p_payload->'hints')
    loop
      insert into uqi.question_hints(question_id,hint_order,hint_text,hint_payload)
      values(
        v_question_id,
        (v_item->>'order')::smallint,
        trim(coalesce(v_item->>'text','')),
        coalesce(v_item->'payload','{}'::jsonb)
      );
    end loop;
  end if;

  if jsonb_typeof(p_payload->'sources')='array' then
    for v_source in select value from jsonb_array_elements(p_payload->'sources')
    loop
      insert into uqi.question_sources(
        question_id,source_title,source_url,publisher,source_type,
        accessed_at,published_at,evidence_excerpt,reliability_note,reliability_score
      ) values(
        v_question_id,
        trim(coalesce(v_source->>'title','')),
        nullif(v_source->>'url',''),
        nullif(v_source->>'publisher',''),
        coalesce(nullif(v_source->>'type',''),'official'),
        nullif(v_source->>'accessedAt','')::timestamptz,
        nullif(v_source->>'publishedAt','')::timestamptz,
        nullif(v_source->>'evidenceExcerpt',''),
        nullif(v_source->>'reliabilityNote',''),
        coalesce((v_source->>'reliabilityScore')::numeric,0.50)
      );
    end loop;
  end if;

  v_assessment := p_payload->'difficultyAssessment';
  if jsonb_typeof(v_assessment)='object' then
    insert into uqi.question_difficulty_assessments(
      question_id,assessed_difficulty,reasoning_steps,rationale,
      assumed_knowledge,estimated_success_rate,observed_success_rate,
      sample_size,median_response_ms,calibration_status
    ) values(
      v_question_id,
      v_difficulty,
      (v_assessment->>'reasoningSteps')::smallint,
      trim(coalesce(v_assessment->>'rationale','')),
      nullif(v_assessment->>'assumedKnowledge',''),
      (v_assessment->>'estimatedSuccessRate')::numeric,
      null,
      0,
      null,
      'initial'
    );
  end if;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(v_uid,'question_draft_created','question',v_question_id::text,
    jsonb_build_object('category',p_payload->>'category','difficulty',v_difficulty));

  return jsonb_build_object('created',true,'questionId',v_question_id,'status','draft');
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_create_question_batch(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_item jsonb;
  v_result jsonb;
  v_results jsonb := '[]'::jsonb;
  v_created integer := 0;
  v_failed integer := 0;
  v_index integer := 0;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;
  if jsonb_typeof(p_payload)<>'array' then raise exception 'batch_payload_must_be_array'; end if;
  if jsonb_array_length(p_payload)<1 or jsonb_array_length(p_payload)>50 then
    raise exception 'batch_size_must_be_1_to_50';
  end if;

  for v_item in select value from jsonb_array_elements(p_payload)
  loop
    v_index := v_index+1;
    begin
      v_result := uqi.uqi_admin_create_question(v_item);
      v_results := v_results || jsonb_build_array(
        jsonb_build_object('index',v_index,'success',true,'result',v_result)
      );
      v_created := v_created+1;
    exception when others then
      v_results := v_results || jsonb_build_array(
        jsonb_build_object('index',v_index,'success',false,'error',sqlerrm)
      );
      v_failed := v_failed+1;
    end;
  end loop;

  return jsonb_build_object(
    'created',v_created,
    'failed',v_failed,
    'results',v_results
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_uid uuid:=auth.uid();
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then
    raise exception 'reviewer_not_authorized';
  end if;

  return jsonb_build_object(
    'games',(select count(*) from uqi.game_catalog where active),
    'worlds',(select count(*) from uqi.game_worlds),
    'stages_total',(select count(*) from uqi.game_stages),
    'stages_preserved',(select count(*) from uqi.game_stages where stage_status='legacy_preserved'),
    'stages_planned',(select count(*) from uqi.game_stages where stage_status='planned'),
    'stages_pending_review',(select count(*) from uqi.game_stages where stage_status='pending_review'),
    'stages_published',(select count(*) from uqi.game_stages where stage_status='published'),
    'questions_total',(select count(*) from uqi.questions),
    'questions_draft',(select count(*) from uqi.questions where status='draft'),
    'questions_pending_review',(select count(*) from uqi.questions where status='pending_review'),
    'questions_approved',(select count(*) from uqi.questions where status='approved'),
    'questions_rejected',(select count(*) from uqi.questions where status='rejected'),
    'attempts_total',coalesce((select sum(attempts) from uqi.question_analytics),0)
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_queue_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_question uqi.questions%rowtype;
  v_errors jsonb := '[]'::jsonb;
  v_count integer;
  v_correct integer;
  v_source_score numeric;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;

  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('draft','needs_update') then
    raise exception 'question_not_queueable';
  end if;

  if length(trim(v_question.question_text))<8 then
    v_errors := v_errors || jsonb_build_array('question_text_too_short');
  end if;
  if length(trim(v_question.correct_answer))=0 then
    v_errors := v_errors || jsonb_build_array('correct_answer_missing');
  end if;
  if length(trim(coalesce(v_question.explanation,'')))<15 then
    v_errors := v_errors || jsonb_build_array('explanation_missing_or_too_short');
  end if;

  if v_question.question_type='multiple_choice' then
    select count(*),count(*) filter(where is_correct)
    into v_count,v_correct
    from uqi.question_options where question_id=p_question_id;
    if v_count<>4 then v_errors := v_errors || jsonb_build_array('multiple_choice_requires_four_options'); end if;
    if v_correct<>1 then v_errors := v_errors || jsonb_build_array('multiple_choice_requires_one_correct_option'); end if;
    if not exists(
      select 1 from uqi.question_options
      where question_id=p_question_id and is_correct
        and lower(trim(option_text))=lower(trim(v_question.correct_answer))
    ) then v_errors := v_errors || jsonb_build_array('answer_option_mismatch'); end if;
  end if;

  select count(*),count(distinct lower(trim(hint_text)))
  into v_count,v_correct
  from uqi.question_hints where question_id=p_question_id;
  if v_count<>3 or v_correct<>3 then
    v_errors := v_errors || jsonb_build_array('three_distinct_hints_required');
  end if;

  select count(*),max(reliability_score)
  into v_count,v_source_score
  from uqi.question_sources where question_id=p_question_id;
  if v_count=0 or v_source_score<0.65 then
    v_errors := v_errors || jsonb_build_array('reliable_source_required');
  end if;
  if exists(
    select 1 from uqi.question_sources
    where question_id=p_question_id
      and coalesce(source_url,'')=''
      and coalesce(evidence_excerpt,'')=''
  ) then v_errors := v_errors || jsonb_build_array('source_evidence_required'); end if;

  if not exists(
    select 1 from uqi.question_difficulty_assessments a
    join uqi.difficulty_rubrics d on d.difficulty=a.assessed_difficulty
    where a.question_id=p_question_id
      and a.assessed_difficulty=v_question.difficulty
      and a.reasoning_steps between d.min_reasoning_steps and d.max_reasoning_steps
      and a.estimated_success_rate between d.target_success_min and d.target_success_max
      and length(trim(a.rationale))>=20
  ) then v_errors := v_errors || jsonb_build_array('difficulty_assessment_missing_or_inconsistent'); end if;

  if v_question.target_audience='children' and (
    v_question.content_safety_status<>'approved' or v_question.is_sensitive
  ) then v_errors := v_errors || jsonb_build_array('child_safety_approval_required'); end if;

  if exists(
    select 1 from uqi.questions q
    where q.id<>p_question_id and q.status in ('pending_review','verified','approved')
      and (q.exact_hash=v_question.exact_hash
        or similarity(q.question_text,v_question.question_text)>=0.82)
  ) then v_errors := v_errors || jsonb_build_array('possible_duplicate_requires_review'); end if;

  if jsonb_array_length(v_errors)>0 then
    return jsonb_build_object('queued',false,'errors',v_errors);
  end if;

  update uqi.questions set status='pending_review',updated_at=now()
  where id=p_question_id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id)
  values(v_uid,'question_queued_for_review','question',p_question_id::text);

  return jsonb_build_object('queued',true,'questionId',p_question_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_record_verification(p_question_id uuid, p_verdict text, p_confidence numeric, p_findings jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_expertise text[];
  v_category text;
  v_question uqi.questions%rowtype;
  v_id uuid;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if p_verdict not in ('pass','fail','uncertain') then raise exception 'invalid_verdict'; end if;
  if p_confidence is null or p_confidence<0 or p_confidence>1 then raise exception 'invalid_confidence'; end if;
  if p_verdict='pass' and p_confidence<0.90 then raise exception 'passing_verification_requires_90_percent_confidence'; end if;

  select * into v_question from uqi.questions where id=p_question_id;
  if not found then raise exception 'question_not_found'; end if;
  select c.code into v_category from uqi.categories c where c.id=v_question.category_id;
  select coalesce(display_name,'Qualified reviewer'),expertise_categories
    into v_name,v_expertise
  from uqi.reviewer_profiles
  where user_id=v_uid and is_qualified=true;

  if not found then raise exception 'reviewer_not_authorized'; end if;
  if not ('all'=any(v_expertise) or v_category=any(v_expertise)
      or (v_category='islamic' and 'islamic_studies'=any(v_expertise))) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;
  if v_question.target_audience='children'
     and not ('all'=any(v_expertise) or 'child_safety'=any(v_expertise)) then
    raise exception 'child_safety_reviewer_expertise_required';
  end if;

  insert into uqi.verification_runs(
    question_id,verifier_name,verdict,confidence,findings,verifier_id
  ) values(
    p_question_id,v_name,p_verdict,p_confidence,coalesce(p_findings,'{}'::jsonb),v_uid
  ) returning id into v_id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(v_uid,'question_verification_recorded','question',p_question_id::text,
    jsonb_build_object('verdict',p_verdict,'confidence',p_confidence,'verificationId',v_id));

  return jsonb_build_object('recorded',true,'verificationId',v_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_review_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_expertise text[];
  v_result jsonb;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  select expertise_categories into v_expertise
  from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true;
  if not found then raise exception 'reviewer_not_authorized'; end if;

  select coalesce(jsonb_agg(qj.item order by qj.created_at),'[]'::jsonb)
  into v_result
  from (
    select q.created_at,
      jsonb_build_object(
        'id',q.id,
        'category',c.code,
        'question',q.question_text,
        'correctAnswer',q.correct_answer,
        'type',q.question_type,
        'difficulty',q.difficulty,
        'language',q.language,
        'explanation',q.explanation,
        'status',q.status,
        'targetAudience',q.target_audience,
        'ageMin',q.age_min,
        'ageMax',q.age_max,
        'contentSafety',q.content_safety_status,
        'isSensitive',q.is_sensitive,
        'isTimeSensitive',q.is_time_sensitive,
        'questionPayload',uqi.public_question_payload(q.question_payload),
        'options',coalesce((
          select jsonb_agg(jsonb_build_object(
            'order',o.option_order,'text',o.option_text,'isCorrect',o.is_correct
          ) order by o.option_order)
          from uqi.question_options o where o.question_id=q.id
        ),'[]'::jsonb),
        'hints',coalesce((
          select jsonb_agg(jsonb_build_object(
            'order',h.hint_order,'text',h.hint_text
          ) order by h.hint_order)
          from uqi.question_hints h where h.question_id=q.id
        ),'[]'::jsonb),
        'sources',coalesce((
          select jsonb_agg(jsonb_build_object(
            'title',s.source_title,
            'url',s.source_url,
            'publisher',s.publisher,
            'type',s.source_type,
            'excerpt',s.evidence_excerpt,
            'reliability',s.reliability_score,
            'reliabilityNote',s.reliability_note,
            'checkedAt',s.source_checked_at
          ) order by s.reliability_score desc)
          from uqi.question_sources s where s.question_id=q.id
        ),'[]'::jsonb),
        'verification',coalesce((
          select jsonb_agg(jsonb_build_object(
            'verifier',v.verifier_name,
            'verifierId',v.verifier_id,
            'verdict',v.verdict,
            'confidence',v.confidence,
            'findings',v.findings,
            'checkedAt',v.checked_at
          ) order by v.checked_at desc)
          from uqi.verification_runs v where v.question_id=q.id
        ),'[]'::jsonb),
        'difficultyAssessment',(
          select jsonb_build_object(
            'level',a.assessed_difficulty,
            'steps',a.reasoning_steps,
            'rationale',a.rationale,
            'assumedKnowledge',a.assumed_knowledge,
            'estimatedSuccess',a.estimated_success_rate,
            'observedSuccess',a.observed_success_rate,
            'sampleSize',a.sample_size,
            'calibrationStatus',a.calibration_status
          )
          from uqi.question_difficulty_assessments a
          where a.question_id=q.id
        )
      ) as item
    from uqi.questions q
    join uqi.categories c on c.id=q.category_id
    where q.status in ('pending_review','verified','needs_update')
      and (
        'all'=any(v_expertise)
        or c.code=any(v_expertise)
        or (c.code='islamic' and 'islamic_studies'=any(v_expertise))
      )
    order by q.created_at
    limit 100
  ) qj;
  return v_result;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_admin_stage_plan()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then
    raise exception 'reviewer_not_authorized';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'gameCode',g.game_code,
    'nameAr',g.display_name_ar,
    'targetStages',g.target_stage_count,
    'legacyStages',g.legacy_stage_count,
    'worlds',(
      select jsonb_agg(jsonb_build_object(
        'worldNumber',w.world_number,
        'title',w.title_ar,
        'tier',w.difficulty_tier,
        'totalStages',(select count(*) from uqi.game_stages s where s.world_id=w.id),
        'preserved',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='legacy_preserved'),
        'planned',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='planned'),
        'published',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='published')
      ) order by w.world_number)
      from uqi.game_worlds w where w.game_code=g.game_code
    )
  ) order by g.game_code),'[]'::jsonb)
  into v_result
  from uqi.game_catalog g
  where g.active=true;
  return v_result;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_get_game_worlds(p_game_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth'
AS $function$
declare
  v_player uuid := auth.uid();
  v_result jsonb;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if not exists(select 1 from uqi.game_catalog where game_code=p_game_code and active) then
    raise exception 'game_not_found_or_inactive';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'worldNumber',w.world_number,
    'titleAr',w.title_ar,
    'titleEn',w.title_en,
    'themeCode',w.theme_code,
    'difficultyTier',w.difficulty_tier,
    'totalStages',(select count(*) from uqi.game_stages s where s.world_id=w.id),
    'publishedStages',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='published')
  ) order by w.world_number),'[]'::jsonb)
  into v_result
  from uqi.game_worlds w
  where w.game_code=p_game_code;

  return v_result;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_get_question_hint(p_ticket_id uuid, p_hint_order smallint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_player uuid := auth.uid();
  v_ticket uqi.stage_attempt_tickets%rowtype;
  v_question uqi.questions%rowtype;
  v_policy uqi.game_hint_policies%rowtype;
  v_hint uqi.question_hints%rowtype;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if p_hint_order not between 1 and 3 then raise exception 'invalid_hint_order'; end if;

  select * into v_ticket from uqi.stage_attempt_tickets
    where ticket_id=p_ticket_id and player_id=v_player
      and expires_at>now() and consumed_at is null
    for update;
  if not found then raise exception 'ticket_expired_or_consumed'; end if;
  if p_hint_order > v_ticket.highest_hint_order+1 then
    raise exception 'hints_must_be_requested_in_order';
  end if;

  select * into v_question from uqi.questions where id=v_ticket.question_id;
  select * into v_policy from uqi.game_hint_policies
    where game_code=v_ticket.game_code and difficulty=v_question.difficulty
      and hint_order=p_hint_order and enabled=true;
  if not found then raise exception 'hint_policy_not_available'; end if;

  select * into v_hint from uqi.question_hints
    where question_id=v_question.id and hint_order=p_hint_order;
  if not found then raise exception 'hint_not_available'; end if;

  update uqi.stage_attempt_tickets
    set highest_hint_order=greatest(highest_hint_order,p_hint_order)
    where ticket_id=p_ticket_id;

  insert into uqi.stage_hint_events(ticket_id,player_id,hint_order,billing_mode,coin_cost)
  values(p_ticket_id,v_player,p_hint_order,v_policy.billing_mode,v_policy.coin_cost)
  on conflict(ticket_id,hint_order) do nothing;

  return jsonb_build_object(
    'hintOrder',p_hint_order,
    'hintText',v_hint.hint_text,
    'hintPayload',uqi.public_question_payload(v_hint.hint_payload),
    'billingMode',v_policy.billing_mode,
    'coinCost',v_policy.coin_cost
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_get_stage_bundle(p_game_code text, p_stage_number integer, p_language text DEFAULT 'ar'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_player uuid := auth.uid();
  v_game uqi.game_catalog%rowtype;
  v_stage uqi.game_stages%rowtype;
  v_world_number smallint;
  v_items jsonb := '[]'::jsonb;
  v_item record;
  v_ticket uuid;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  select * into v_game from uqi.game_catalog
    where game_code=p_game_code and active=true;
  if not found then raise exception 'game_not_found_or_inactive'; end if;
  if p_language not in ('ar','en') then raise exception 'unsupported_language'; end if;

  select * into v_stage from uqi.game_stages s
  where s.game_code=p_game_code and s.stage_number=p_stage_number
    and s.stage_status='published' and s.language=p_language;
  if not found then raise exception 'stage_not_published'; end if;

  select world_number into v_world_number
  from uqi.game_worlds where id=v_stage.world_id;

  if exists (
    select 1 from uqi.game_stage_questions sq
    join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id
      and (
        q.status <> 'approved'
        or (q.valid_until is not null and q.valid_until <= now())
        or (v_game.target_audience='children' and (
          q.target_audience not in ('children','family')
          or q.content_safety_status <> 'approved'
          or q.is_sensitive
        ))
      )
  ) then
    update uqi.game_stages
      set stage_status='pending_review',published_at=null,updated_at=now()
      where id=v_stage.id;
    return jsonb_build_object('error','stage_content_failed_live_safety_check');
  end if;

  for v_item in
    select q.id,q.question_text,q.question_type,q.difficulty,q.language,
      uqi.public_question_payload(q.question_payload) as safe_payload,
      sq.interaction_mode,
      coalesce((
        select jsonb_agg(jsonb_build_object('order',o.option_order,'text',o.option_text) order by o.option_order)
        from uqi.question_options o where o.question_id=q.id
      ),'[]'::jsonb) as options,
      (select count(*) from uqi.question_hints h where h.question_id=q.id) as hint_count
    from uqi.game_stage_questions sq
    join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id and q.status='approved'
    order by sq.slot_order
  loop
    select ticket_id into v_ticket
    from uqi.stage_attempt_tickets
    where game_code=p_game_code and stage_id=v_stage.id
      and question_id=v_item.id and player_id=v_player
      and expires_at>now() and consumed_at is null
    order by created_at desc limit 1;

    if v_ticket is null then
      if (
        select count(*) from uqi.stage_attempt_tickets
        where game_code=p_game_code and stage_id=v_stage.id
          and player_id=v_player and created_at>now()-interval '10 minutes'
      ) >= 3 then
        raise exception 'stage_ticket_rate_limited';
      end if;
      insert into uqi.stage_attempt_tickets(
        game_code,stage_id,question_id,player_id,max_attempts
      ) values(
        p_game_code,v_stage.id,v_item.id,v_player,
        case when v_item.question_type='multiple_choice' then 2 else 3 end
      ) returning ticket_id into v_ticket;
    end if;

    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'questionId',v_item.id,
      'ticketId',v_ticket,
      'question',v_item.question_text,
      'type',v_item.question_type,
      'interactionMode',v_item.interaction_mode,
      'difficulty',v_item.difficulty,
      'language',v_item.language,
      'payload',v_item.safe_payload,
      'options',v_item.options,
      'hintCount',v_item.hint_count,
      'maxAttempts',case when v_item.question_type='multiple_choice' then 2 else 3 end
    ));
  end loop;

  if jsonb_array_length(v_items) < v_stage.required_questions then
    return jsonb_build_object('error','stage_has_insufficient_valid_questions');
  end if;

  return jsonb_build_object(
    'gameCode',p_game_code,
    'stageNumber',v_stage.stage_number,
    'worldNumber',v_world_number,
    'stageInWorld',v_stage.stage_in_world,
    'engine',v_stage.engine_code,
    'engineMode',v_stage.engine_mode,
    'targetDifficulty',v_stage.target_difficulty,
    'status',v_stage.stage_status,
    'questions',v_items
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_get_world_stages(p_game_code text, p_world_number integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth'
AS $function$
declare
  v_player uuid := auth.uid();
  v_result jsonb;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if p_world_number<1 or p_world_number>50 then raise exception 'invalid_world_number'; end if;
  if not exists(select 1 from uqi.game_catalog where game_code=p_game_code and active) then
    raise exception 'game_not_found_or_inactive';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'stageNumber',s.stage_number,
    'stageInWorld',s.stage_in_world,
    'status',s.stage_status,
    'difficulty',s.target_difficulty,
    'difficultyTier',s.difficulty_tier,
    'engine',s.engine_code,
    'engineMode',s.engine_mode,
    'language',s.language,
    'requiredQuestions',s.required_questions
  ) order by s.stage_in_world),'[]'::jsonb)
  into v_result
  from uqi.game_stages s
  join uqi.game_worlds w on w.id=s.world_id
  where s.game_code=p_game_code and w.world_number=p_world_number;

  return v_result;
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_publish_stage_by_number(p_game_code text, p_stage_number integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'uqi', 'auth', 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_stage_id uuid;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;
  select id into v_stage_id from uqi.game_stages
  where game_code=p_game_code and stage_number=p_stage_number;
  if v_stage_id is null then raise exception 'stage_not_found'; end if;
  return uqi.uqi_publish_stage_for_reviewer(v_stage_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_publish_stage_for_reviewer(p_stage_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then
    raise exception 'reviewer_not_authorized';
  end if;
  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id)
  values(v_uid,'stage_publish_requested','game_stage',p_stage_id::text);
  return uqi.publish_game_stage(p_stage_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_review_question(p_question_id uuid, p_decision uqi.review_decision, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if not exists (
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;

  return uqi.review_question(p_question_id,v_uid,p_decision,p_notes);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.uqi_submit_stage_answer(p_ticket_id uuid, p_answer text DEFAULT NULL::text, p_option_order smallint DEFAULT NULL::smallint, p_response_ms integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'uqi', 'auth'
AS $function$
declare
  v_player uuid := auth.uid();
  v_ticket uqi.stage_attempt_tickets%rowtype;
  v_question uqi.questions%rowtype;
  v_correct boolean := false;
  v_attempt smallint;
  v_remaining smallint;
  v_answer text;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if p_response_ms is not null and (p_response_ms < 0 or p_response_ms > 3600000) then
    raise exception 'invalid_response_time';
  end if;

  select * into v_ticket from uqi.stage_attempt_tickets
    where ticket_id=p_ticket_id and player_id=v_player
    for update;
  if not found or v_ticket.expires_at <= now() or v_ticket.consumed_at is not null then
    raise exception 'ticket_expired_or_consumed';
  end if;
  if v_ticket.attempts_used >= v_ticket.max_attempts then raise exception 'attempt_limit_reached'; end if;

  select * into v_question from uqi.questions
    where id=v_ticket.question_id and status='approved';
  if not found then raise exception 'question_unavailable'; end if;

  if v_question.question_type='multiple_choice' then
    if p_option_order is null or p_option_order not between 1 and 4 then
      raise exception 'valid_option_order_required';
    end if;
    select is_correct into v_correct
      from uqi.question_options
      where question_id=v_question.id and option_order=p_option_order;
    if v_correct is null then raise exception 'option_not_found'; end if;
  else
    if p_answer is null or length(trim(p_answer))=0 then raise exception 'answer_required'; end if;
    v_answer := uqi.normalize_question_text(p_answer);
    v_correct := v_answer=uqi.normalize_question_text(v_question.correct_answer)
      or exists (
        select 1 from uqi.question_answer_variants av
        where av.question_id=v_question.id
          and v_answer=uqi.normalize_question_text(av.answer_text)
      );
  end if;

  v_attempt := v_ticket.attempts_used+1;
  v_remaining := v_ticket.max_attempts-v_attempt;
  insert into uqi.stage_attempt_results(
    ticket_id,game_code,stage_id,question_id,player_id,is_correct,attempt_number,
    hint_order_used,response_ms
  )
  values(
    v_ticket.ticket_id,v_ticket.game_code,v_ticket.stage_id,v_ticket.question_id,v_player,
    coalesce(v_correct,false),v_attempt,v_ticket.highest_hint_order,p_response_ms
  );

  update uqi.stage_attempt_tickets
    set attempts_used=v_attempt,
        consumed_at=case when v_correct or v_remaining=0 then now() else null end
    where ticket_id=v_ticket.ticket_id;

  return jsonb_build_object(
    'correct',coalesce(v_correct,false),
    'attemptsUsed',v_attempt,
    'attemptsRemaining',greatest(v_remaining,0),
    'completed',coalesce(v_correct,false),
    'explanation',case when v_correct then v_question.explanation else null end
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.validate_question_for_approval(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'uqi', 'public'
AS $function$
declare
  q uqi.questions%rowtype;
  v_errors jsonb := '[]'::jsonb;
  v_count integer;
  v_correct integer;
  v_review_id uuid;
  v_review_decision uqi.review_decision;
  v_reviewer uuid;
  v_latest_verdict text;
  v_latest_confidence numeric;
  v_max_source_score numeric;
  v_min_steps smallint;
  v_max_steps smallint;
  v_success_min numeric;
  v_success_max numeric;
begin
  select * into q from uqi.questions where id = p_question_id;
  if not found then
    return jsonb_build_object('valid', false, 'errors', jsonb_build_array('question_not_found'));
  end if;

  if length(trim(q.question_text)) < 8 then
    v_errors := v_errors || jsonb_build_array('question_text_too_short');
  end if;
  if length(trim(coalesce(q.correct_answer,''))) = 0 then
    v_errors := v_errors || jsonb_build_array('correct_answer_missing');
  end if;
  if length(trim(coalesce(q.explanation,''))) < 15 then
    v_errors := v_errors || jsonb_build_array('explanation_missing_or_too_short');
  end if;
  if q.valid_until is not null and q.valid_until < now() then
    v_errors := v_errors || jsonb_build_array('question_expired');
  end if;
  if q.question_type = 'multiple_choice' then
    select count(*), count(*) filter (where is_correct) into v_count, v_correct
    from uqi.question_options where question_id = q.id;
    if v_count <> 4 then v_errors := v_errors || jsonb_build_array('multiple_choice_requires_four_options'); end if;
    if v_correct <> 1 then v_errors := v_errors || jsonb_build_array('multiple_choice_requires_exactly_one_correct_option'); end if;
    if not exists (
      select 1 from uqi.question_options
      where question_id=q.id and is_correct
        and lower(trim(option_text))=lower(trim(q.correct_answer))
    ) then
      v_errors := v_errors || jsonb_build_array('correct_answer_must_match_correct_option');
    end if;
  elsif q.question_type = 'true_false' then
    if lower(trim(q.correct_answer)) not in ('true','false','صح','صحيح','خطأ','خاطئ') then
      v_errors := v_errors || jsonb_build_array('true_false_answer_invalid');
    end if;
  end if;

  select count(*), count(distinct lower(trim(hint_text)))
    into v_count, v_correct
  from uqi.question_hints where question_id=q.id;
  if v_count <> 3 or v_correct <> 3 then
    v_errors := v_errors || jsonb_build_array('exactly_three_distinct_progressive_hints_required');
  end if;
  if exists (select 1 from uqi.question_hints where question_id=q.id and length(trim(hint_text)) > 240) then
    v_errors := v_errors || jsonb_build_array('hint_too_long');
  end if;

  select count(*), max(reliability_score) into v_count, v_max_source_score
  from uqi.question_sources where question_id=q.id;
  if v_count < 1 then
    v_errors := v_errors || jsonb_build_array('source_required');
  elsif v_max_source_score < 0.65 then
    v_errors := v_errors || jsonb_build_array('source_reliability_below_threshold');
  end if;
  if exists (
    select 1 from uqi.question_sources
    where question_id=q.id and coalesce(source_url,'')='' and coalesce(evidence_excerpt,'')=''
  ) then
    v_errors := v_errors || jsonb_build_array('source_must_include_url_or_evidence');
  end if;
  if q.category_id = (select id from uqi.categories where code='islamic') and not exists (
    select 1 from uqi.question_sources
    where question_id=q.id and source_type in ('primary_text','academic','official')
      and length(trim(coalesce(evidence_excerpt,''))) >= 20
  ) then
    v_errors := v_errors || jsonb_build_array('islamic_content_requires_primary_or_academic_evidence');
  end if;
  if q.category_id = (select id from uqi.categories where code='football') and q.as_of_at is null then
    v_errors := v_errors || jsonb_build_array('football_fact_requires_as_of_timestamp');
  end if;

  select verdict, confidence into v_latest_verdict, v_latest_confidence
  from uqi.verification_runs where question_id=q.id
  order by checked_at desc limit 1;
  if v_latest_verdict is distinct from 'pass' or coalesce(v_latest_confidence,0) < 0.90 then
    v_errors := v_errors || jsonb_build_array('latest_verification_must_pass_at_90_percent_or_higher');
  end if;

  select min_reasoning_steps, max_reasoning_steps, target_success_min, target_success_max
    into v_min_steps, v_max_steps, v_success_min, v_success_max
  from uqi.difficulty_rubrics where difficulty=q.difficulty;
  if not exists (
    select 1 from uqi.question_difficulty_assessments a
    where a.question_id=q.id
      and a.assessed_difficulty=q.difficulty
      and a.reasoning_steps between v_min_steps and v_max_steps
      and a.estimated_success_rate between v_success_min and v_success_max
      and length(trim(a.rationale)) >= 20
  ) then
    v_errors := v_errors || jsonb_build_array('difficulty_assessment_missing_or_inconsistent');
  end if;

  select id, reviewer_id, decision into v_review_id, v_reviewer, v_review_decision
  from uqi.question_reviews where question_id=q.id
  order by created_at desc limit 1;
  if v_review_id is null or v_review_decision <> 'approve' then
    v_errors := v_errors || jsonb_build_array('latest_human_review_must_approve');
  end if;
  if q.category_id = (select id from uqi.categories where code='islamic')
    and not exists (
      select 1 from uqi.reviewer_profiles
      where user_id=v_reviewer and is_qualified
        and ('islamic' = any(expertise_categories) or 'islamic_studies' = any(expertise_categories))
    ) then
    v_errors := v_errors || jsonb_build_array('islamic_content_requires_qualified_reviewer');
  end if;

  if exists (
    select 1 from uqi.questions other_q
    where other_q.id <> q.id and other_q.status in ('pending_review','verified','approved')
      and (other_q.exact_hash=q.exact_hash or similarity(other_q.question_text,q.question_text) >= 0.82)
  ) then
    v_errors := v_errors || jsonb_build_array('exact_or_near_duplicate_requires_manual_resolution');
  end if;

  return jsonb_build_object('valid', jsonb_array_length(v_errors)=0, 'errors', v_errors);
end;
$function$
;
CREATE OR REPLACE FUNCTION uqi.validate_stage_question_placement()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'uqi', 'public'
AS $function$
declare
  v_question uqi.questions%rowtype;
  v_game uqi.game_catalog%rowtype;
  v_stage uqi.game_stages%rowtype;
begin
  select * into v_stage from uqi.game_stages where id=new.stage_id;
  if not found then raise exception 'stage_not_found'; end if;
  select * into v_game from uqi.game_catalog where game_code=new.game_code;
  if not found then raise exception 'game_not_found'; end if;
  select * into v_question from uqi.questions where id=new.question_id;
  if not found or v_question.status <> 'approved' then
    raise exception 'Only approved questions can be assigned to a stage';
  end if;
  if v_stage.game_code <> new.game_code then
    raise exception 'Stage and content game codes must match';
  end if;
  if v_question.language <> v_stage.language then
    raise exception 'Question language does not match the stage language';
  end if;
  if new.interaction_mode is distinct from v_stage.engine_mode then
    raise exception 'Question interaction mode does not match the stage engine';
  end if;
  if v_stage.engine_mode='multiple_choice' and v_question.question_type<>'multiple_choice' then
    raise exception 'Multiple choice stage requires a multiple choice question';
  end if;
  if v_stage.engine_mode='true_false' and v_question.question_type<>'true_false' then
    raise exception 'True false stage requires a true false question';
  end if;
  if v_stage.engine_mode not in ('multiple_choice','true_false')
     and v_question.question_type in ('multiple_choice','true_false') then
    raise exception 'Interactive stage requires a short answer or logic puzzle question';
  end if;
  if v_question.valid_until is not null and v_question.valid_until < now() then
    raise exception 'Expired questions cannot be assigned to a stage';
  end if;
  if v_game.target_audience='children' then
    if v_question.target_audience not in ('children','family')
       or v_question.content_safety_status <> 'approved'
       or v_question.is_sensitive then
      raise exception 'Children game accepts only child-safe approved content';
    end if;
    if v_question.age_min is not null and v_question.age_min > 14 then
      raise exception 'Question minimum age is outside the child audience policy';
    end if;
  end if;
  if v_stage.target_difficulty is not null
     and abs(v_question.difficulty-v_stage.target_difficulty)>1 then
    raise exception 'Question difficulty is outside the stage tolerance';
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_assign_question_by_number(p_game_code text, p_stage_number integer, p_question_id uuid, p_slot_order smallint DEFAULT 1)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_assign_question_by_number(p_game_code,p_stage_number,p_question_id,p_slot_order); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_assign_question_to_stage(p_stage_id uuid, p_question_id uuid, p_slot_order smallint DEFAULT 1)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_assign_question_to_stage(p_stage_id,p_question_id,p_slot_order); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_create_question(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_create_question(p_payload); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_create_question_batch(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_create_question_batch(p_payload); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_overview()
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_overview(); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_queue_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_queue_question(p_question_id); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_record_verification(p_question_id uuid, p_verdict text, p_confidence numeric, p_findings jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_record_verification(p_question_id,p_verdict,p_confidence,p_findings); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_review_queue()
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_review_queue(); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_admin_stage_plan()
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_admin_stage_plan(); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_get_game_worlds(p_game_code text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_get_game_worlds(p_game_code); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_get_question_hint(p_ticket_id uuid, p_hint_order smallint)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_get_question_hint(p_ticket_id,p_hint_order); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_get_stage_bundle(p_game_code text, p_stage_number integer, p_language text DEFAULT 'ar'::text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_get_stage_bundle(p_game_code,p_stage_number,p_language); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_get_world_stages(p_game_code text, p_world_number integer)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_get_world_stages(p_game_code,p_world_number); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_publish_stage(p_stage_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_publish_stage_for_reviewer(p_stage_id); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_publish_stage_by_number(p_game_code text, p_stage_number integer)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_publish_stage_by_number(p_game_code,p_stage_number); $function$
;
CREATE OR REPLACE FUNCTION public.uqi_review_question(p_question_id uuid, p_decision text, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$
  select uqi.uqi_review_question(
    p_question_id,
    p_decision::uqi.review_decision,
    p_notes
  );
$function$
;
CREATE OR REPLACE FUNCTION public.uqi_submit_stage_answer(p_ticket_id uuid, p_answer text DEFAULT NULL::text, p_option_order smallint DEFAULT NULL::smallint, p_response_ms integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public', 'uqi'
AS $function$ select uqi.uqi_submit_stage_answer(p_ticket_id,p_answer,p_option_order,p_response_ms); $function$
;

-- Constraints (primary/unique, checks, then foreign keys)
ALTER TABLE uqi.audit_logs ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);
ALTER TABLE uqi.categories ADD CONSTRAINT categories_pkey PRIMARY KEY (id);
ALTER TABLE uqi.difficulty_rubrics ADD CONSTRAINT difficulty_rubrics_pkey PRIMARY KEY (difficulty);
ALTER TABLE uqi.game_api_keys ADD CONSTRAINT game_api_keys_pkey PRIMARY KEY (id);
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_pkey PRIMARY KEY (game_code);
ALTER TABLE uqi.game_engine_catalog ADD CONSTRAINT game_engine_catalog_pkey PRIMARY KEY (game_code, engine_code);
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_pkey PRIMARY KEY (game_code, difficulty, hint_order);
ALTER TABLE uqi.game_integrations ADD CONSTRAINT game_integrations_pkey PRIMARY KEY (id);
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_pkey PRIMARY KEY (id);
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_pkey PRIMARY KEY (id);
ALTER TABLE uqi.game_worlds ADD CONSTRAINT game_worlds_pkey PRIMARY KEY (id);
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_pkey PRIMARY KEY (id);
ALTER TABLE uqi.generation_jobs ADD CONSTRAINT generation_jobs_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_analytics ADD CONSTRAINT question_analytics_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_answer_variants ADD CONSTRAINT question_answer_variants_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_content_revisions ADD CONSTRAINT question_content_revisions_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_delivery_tickets ADD CONSTRAINT question_delivery_tickets_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_pkey PRIMARY KEY (question_id);
ALTER TABLE uqi.question_hints ADD CONSTRAINT question_hints_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_options ADD CONSTRAINT question_options_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_quality_checks ADD CONSTRAINT question_quality_checks_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_reviews ADD CONSTRAINT question_reviews_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_sources ADD CONSTRAINT question_sources_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_tag_links ADD CONSTRAINT question_tag_links_pkey PRIMARY KEY (question_id, tag_id);
ALTER TABLE uqi.question_tags ADD CONSTRAINT question_tags_pkey PRIMARY KEY (id);
ALTER TABLE uqi.question_translations ADD CONSTRAINT question_translations_pkey PRIMARY KEY (id);
ALTER TABLE uqi.questions ADD CONSTRAINT questions_pkey PRIMARY KEY (id);
ALTER TABLE uqi.reviewer_profiles ADD CONSTRAINT reviewer_profiles_pkey PRIMARY KEY (user_id);
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_pkey PRIMARY KEY (id);
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_pkey PRIMARY KEY (ticket_id);
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_pkey PRIMARY KEY (id);
ALTER TABLE uqi.verification_runs ADD CONSTRAINT verification_runs_pkey PRIMARY KEY (id);
ALTER TABLE uqi.categories ADD CONSTRAINT categories_code_key UNIQUE (code);
ALTER TABLE uqi.game_api_keys ADD CONSTRAINT game_api_keys_key_hash_key UNIQUE (key_hash);
ALTER TABLE uqi.game_engine_catalog ADD CONSTRAINT game_engine_catalog_game_code_sort_order_key UNIQUE (game_code, sort_order);
ALTER TABLE uqi.game_integrations ADD CONSTRAINT game_integrations_game_key_key UNIQUE (game_key);
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_game_code_question_id_key UNIQUE (game_code, question_id);
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_stage_id_slot_order_key UNIQUE (stage_id, slot_order);
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_game_code_stage_number_key UNIQUE (game_code, stage_number);
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_world_id_stage_in_world_key UNIQUE (world_id, stage_in_world);
ALTER TABLE uqi.game_worlds ADD CONSTRAINT game_worlds_game_code_world_number_key UNIQUE (game_code, world_number);
ALTER TABLE uqi.generation_jobs ADD CONSTRAINT generation_jobs_idempotency_key_key UNIQUE (idempotency_key);
ALTER TABLE uqi.question_analytics ADD CONSTRAINT question_analytics_question_id_game_key_measured_on_key UNIQUE (question_id, game_key, measured_on);
ALTER TABLE uqi.question_answer_variants ADD CONSTRAINT question_answer_variants_question_id_answer_text_key UNIQUE (question_id, answer_text);
ALTER TABLE uqi.question_content_revisions ADD CONSTRAINT question_content_revisions_question_id_content_version_key UNIQUE (question_id, content_version);
ALTER TABLE uqi.question_delivery_tickets ADD CONSTRAINT question_delivery_tickets_ticket_hash_key UNIQUE (ticket_hash);
ALTER TABLE uqi.question_hints ADD CONSTRAINT question_hints_question_id_hint_order_key UNIQUE (question_id, hint_order);
ALTER TABLE uqi.question_options ADD CONSTRAINT question_options_question_id_option_order_key UNIQUE (question_id, option_order);
ALTER TABLE uqi.question_options ADD CONSTRAINT question_options_question_id_option_text_key UNIQUE (question_id, option_text);
ALTER TABLE uqi.question_tags ADD CONSTRAINT question_tags_tag_key UNIQUE (tag);
ALTER TABLE uqi.question_translations ADD CONSTRAINT question_translations_question_id_language_key UNIQUE (question_id, language);
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_ticket_id_hint_order_key UNIQUE (ticket_id, hint_order);
ALTER TABLE uqi.categories ADD CONSTRAINT categories_code_check CHECK ((code = ANY (ARRAY['culture'::text, 'islamic'::text, 'football'::text, 'puzzles'::text, 'science'::text])));
ALTER TABLE uqi.difficulty_rubrics ADD CONSTRAINT difficulty_rubrics_check CHECK ((min_reasoning_steps <= max_reasoning_steps));
ALTER TABLE uqi.difficulty_rubrics ADD CONSTRAINT difficulty_rubrics_check1 CHECK ((((target_success_min >= (0)::numeric) AND (target_success_min <= (1)::numeric)) AND ((target_success_max >= (0)::numeric) AND (target_success_max <= (1)::numeric))));
ALTER TABLE uqi.difficulty_rubrics ADD CONSTRAINT difficulty_rubrics_check2 CHECK ((target_success_min <= target_success_max));
ALTER TABLE uqi.difficulty_rubrics ADD CONSTRAINT difficulty_rubrics_difficulty_check CHECK (((difficulty >= 1) AND (difficulty <= 5)));
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_default_language_check CHECK ((default_language = ANY (ARRAY['ar'::text, 'en'::text])));
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_game_code_check CHECK ((game_code = ANY (ARRAY['world_alabqari'::text, 'little_genius'::text])));
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_legacy_stage_count_check CHECK ((legacy_stage_count >= 0));
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_target_audience_check CHECK ((target_audience = ANY (ARRAY['general'::text, 'children'::text, 'family'::text])));
ALTER TABLE uqi.game_catalog ADD CONSTRAINT game_catalog_target_stage_count_check CHECK (((target_stage_count >= 1) AND (target_stage_count <= 10000)));
ALTER TABLE uqi.game_engine_catalog ADD CONSTRAINT game_engine_catalog_engine_mode_check CHECK ((engine_mode = ANY (ARRAY['multiple_choice'::text, 'true_false'::text, 'short_answer'::text, 'logic_puzzle'::text, 'sequence'::text, 'matching'::text, 'word_order'::text, 'fill_blank'::text, 'image_riddle'::text])));
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_billing_mode_check CHECK ((billing_mode = ANY (ARRAY['free'::text, 'game_coins'::text, 'rewarded_ad'::text])));
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_coin_cost_check CHECK ((coin_cost >= 0));
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_hint_kind_check CHECK ((hint_kind = ANY (ARRAY['direction'::text, 'narrowing'::text, 'strong_clue'::text])));
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_hint_order_check CHECK (((hint_order >= 1) AND (hint_order <= 3)));
ALTER TABLE uqi.game_integrations ADD CONSTRAINT game_integrations_rate_limit_per_minute_check CHECK (((rate_limit_per_minute >= 1) AND (rate_limit_per_minute <= 10000)));
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_interaction_mode_check CHECK ((interaction_mode = ANY (ARRAY['multiple_choice'::text, 'true_false'::text, 'short_answer'::text, 'logic_puzzle'::text, 'sequence'::text, 'matching'::text, 'word_order'::text, 'fill_blank'::text, 'image_riddle'::text])));
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_slot_order_check CHECK (((slot_order >= 1) AND (slot_order <= 10)));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_difficulty_tier_check CHECK (((difficulty_tier >= 1) AND (difficulty_tier <= 5)));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_engine_mode_check CHECK (((engine_mode IS NULL) OR (engine_mode = ANY (ARRAY['multiple_choice'::text, 'true_false'::text, 'short_answer'::text, 'logic_puzzle'::text, 'sequence'::text, 'matching'::text, 'word_order'::text, 'fill_blank'::text, 'image_riddle'::text]))));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_language_check CHECK ((language = ANY (ARRAY['ar'::text, 'en'::text])));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_required_questions_check CHECK (((required_questions >= 1) AND (required_questions <= 10)));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_stage_in_world_check CHECK (((stage_in_world >= 1) AND (stage_in_world <= 100)));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_stage_number_check CHECK (((stage_number >= 1) AND (stage_number <= 10000)));
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_stage_status_check CHECK ((stage_status = ANY (ARRAY['legacy_preserved'::text, 'planned'::text, 'draft'::text, 'pending_review'::text, 'published'::text, 'disabled'::text])));
ALTER TABLE uqi.game_worlds ADD CONSTRAINT game_worlds_difficulty_tier_check CHECK (((difficulty_tier >= 1) AND (difficulty_tier <= 5)));
ALTER TABLE uqi.game_worlds ADD CONSTRAINT game_worlds_world_number_check CHECK (((world_number >= 1) AND (world_number <= 100)));
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_approved_count_check CHECK ((approved_count >= 0));
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_failed_count_check CHECK ((failed_count >= 0));
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_generated_count_check CHECK ((generated_count >= 0));
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'running'::text, 'paused'::text, 'completed'::text, 'failed'::text, 'cancelled'::text])));
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_target_count_check CHECK ((target_count > 0));
ALTER TABLE uqi.generation_jobs ADD CONSTRAINT generation_jobs_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'running'::text, 'succeeded'::text, 'failed'::text, 'retrying'::text])));
ALTER TABLE uqi.question_analytics ADD CONSTRAINT question_analytics_check CHECK ((correct_count <= attempts));
ALTER TABLE uqi.question_answer_variants ADD CONSTRAINT question_answer_variants_answer_text_check CHECK ((length(TRIM(BOTH FROM answer_text)) > 0));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_calibration_status_check CHECK ((calibration_status = ANY (ARRAY['initial'::text, 'calibrated'::text, 'review_required'::text])));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_estimated_success_rate_check CHECK (((estimated_success_rate >= (0)::numeric) AND (estimated_success_rate <= (1)::numeric)));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_median_response_ms_check CHECK (((median_response_ms IS NULL) OR (median_response_ms >= 0)));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_observed_success_rate_check CHECK (((observed_success_rate >= (0)::numeric) AND (observed_success_rate <= (1)::numeric)));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_rationale_check CHECK ((length(TRIM(BOTH FROM rationale)) >= 20));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_reasoning_steps_check CHECK (((reasoning_steps >= 0) AND (reasoning_steps <= 20)));
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_sample_size_check CHECK ((sample_size >= 0));
ALTER TABLE uqi.question_hints ADD CONSTRAINT question_hints_hint_order_check CHECK (((hint_order >= 1) AND (hint_order <= 3)));
ALTER TABLE uqi.question_options ADD CONSTRAINT question_options_option_order_check CHECK (((option_order >= 1) AND (option_order <= 4)));
ALTER TABLE uqi.question_quality_checks ADD CONSTRAINT question_quality_checks_score_check CHECK (((score >= (0)::numeric) AND (score <= (1)::numeric)));
ALTER TABLE uqi.question_sources ADD CONSTRAINT question_sources_reliability_score_check CHECK (((reliability_score >= (0)::numeric) AND (reliability_score <= (1)::numeric)));
ALTER TABLE uqi.question_sources ADD CONSTRAINT question_sources_source_type_check CHECK ((source_type = ANY (ARRAY['official'::text, 'academic'::text, 'primary_text'::text, 'reference'::text, 'other'::text])));
ALTER TABLE uqi.question_tags ADD CONSTRAINT question_tags_language_check CHECK ((language = ANY (ARRAY['ar'::text, 'en'::text])));
ALTER TABLE uqi.question_translations ADD CONSTRAINT question_translations_language_check CHECK ((language = ANY (ARRAY['ar'::text, 'en'::text])));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_content_safety_status_check CHECK ((content_safety_status = ANY (ARRAY['unreviewed'::text, 'approved'::text, 'blocked'::text])));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_content_version_check CHECK ((content_version > 0));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_difficulty_check CHECK (((difficulty >= 1) AND (difficulty <= 5)));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_language_check CHECK ((language = ANY (ARRAY['ar'::text, 'en'::text])));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_question_text_check CHECK ((length(TRIM(BOTH FROM question_text)) >= 8));
ALTER TABLE uqi.questions ADD CONSTRAINT questions_target_audience_check CHECK ((target_audience = ANY (ARRAY['general'::text, 'children'::text, 'family'::text])));
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_attempt_number_check CHECK (((attempt_number >= 1) AND (attempt_number <= 3)));
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_hint_order_used_check CHECK (((hint_order_used >= 0) AND (hint_order_used <= 3)));
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_response_ms_check CHECK (((response_ms IS NULL) OR ((response_ms >= 0) AND (response_ms <= 3600000))));
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_attempts_used_check CHECK (((attempts_used >= 0) AND (attempts_used <= 3)));
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_highest_hint_order_check CHECK (((highest_hint_order >= 0) AND (highest_hint_order <= 3)));
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_max_attempts_check CHECK (((max_attempts >= 1) AND (max_attempts <= 3)));
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_billing_mode_check CHECK ((billing_mode = ANY (ARRAY['free'::text, 'game_coins'::text, 'rewarded_ad'::text])));
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_hint_order_check CHECK (((hint_order >= 1) AND (hint_order <= 3)));
ALTER TABLE uqi.verification_runs ADD CONSTRAINT verification_runs_confidence_check CHECK (((confidence >= (0)::numeric) AND (confidence <= (1)::numeric)));
ALTER TABLE uqi.verification_runs ADD CONSTRAINT verification_runs_verdict_check CHECK ((verdict = ANY (ARRAY['pass'::text, 'fail'::text, 'uncertain'::text])));
ALTER TABLE uqi.audit_logs ADD CONSTRAINT audit_logs_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES auth.users(id);
ALTER TABLE uqi.game_api_keys ADD CONSTRAINT game_api_keys_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);
ALTER TABLE uqi.game_api_keys ADD CONSTRAINT game_api_keys_game_id_fkey FOREIGN KEY (game_id) REFERENCES uqi.game_integrations(id) ON DELETE CASCADE;
ALTER TABLE uqi.game_engine_catalog ADD CONSTRAINT game_engine_catalog_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_difficulty_fkey FOREIGN KEY (difficulty) REFERENCES uqi.difficulty_rubrics(difficulty);
ALTER TABLE uqi.game_hint_policies ADD CONSTRAINT game_hint_policies_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE RESTRICT;
ALTER TABLE uqi.game_stage_questions ADD CONSTRAINT game_stage_questions_stage_id_fkey FOREIGN KEY (stage_id) REFERENCES uqi.game_stages(id) ON DELETE CASCADE;
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_engine_code_fk FOREIGN KEY (game_code, engine_code) REFERENCES uqi.game_engine_catalog(game_code, engine_code);
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_target_difficulty_fkey FOREIGN KEY (target_difficulty) REFERENCES uqi.difficulty_rubrics(difficulty);
ALTER TABLE uqi.game_stages ADD CONSTRAINT game_stages_world_id_fkey FOREIGN KEY (world_id) REFERENCES uqi.game_worlds(id) ON DELETE CASCADE;
ALTER TABLE uqi.game_worlds ADD CONSTRAINT game_worlds_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.generation_batches ADD CONSTRAINT generation_batches_category_id_fkey FOREIGN KEY (category_id) REFERENCES uqi.categories(id);
ALTER TABLE uqi.generation_jobs ADD CONSTRAINT generation_jobs_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES uqi.generation_batches(id) ON DELETE CASCADE;
ALTER TABLE uqi.generation_jobs ADD CONSTRAINT generation_jobs_result_question_id_fkey FOREIGN KEY (result_question_id) REFERENCES uqi.questions(id);
ALTER TABLE uqi.question_analytics ADD CONSTRAINT question_analytics_game_key_fkey FOREIGN KEY (game_key) REFERENCES uqi.game_integrations(game_key);
ALTER TABLE uqi.question_analytics ADD CONSTRAINT question_analytics_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id);
ALTER TABLE uqi.question_answer_variants ADD CONSTRAINT question_answer_variants_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_content_revisions ADD CONSTRAINT question_content_revisions_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES auth.users(id);
ALTER TABLE uqi.question_content_revisions ADD CONSTRAINT question_content_revisions_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_delivery_tickets ADD CONSTRAINT question_delivery_tickets_game_key_fkey FOREIGN KEY (game_key) REFERENCES uqi.game_integrations(game_key) ON DELETE CASCADE;
ALTER TABLE uqi.question_delivery_tickets ADD CONSTRAINT question_delivery_tickets_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_assessed_difficulty_fkey FOREIGN KEY (assessed_difficulty) REFERENCES uqi.difficulty_rubrics(difficulty);
ALTER TABLE uqi.question_difficulty_assessments ADD CONSTRAINT question_difficulty_assessments_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_hints ADD CONSTRAINT question_hints_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_options ADD CONSTRAINT question_options_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_quality_checks ADD CONSTRAINT question_quality_checks_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_reviews ADD CONSTRAINT question_reviews_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_reviews ADD CONSTRAINT question_reviews_reviewer_id_fkey FOREIGN KEY (reviewer_id) REFERENCES auth.users(id);
ALTER TABLE uqi.question_sources ADD CONSTRAINT question_sources_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_tag_links ADD CONSTRAINT question_tag_links_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_tag_links ADD CONSTRAINT question_tag_links_tag_id_fkey FOREIGN KEY (tag_id) REFERENCES uqi.question_tags(id) ON DELETE CASCADE;
ALTER TABLE uqi.question_translations ADD CONSTRAINT question_translations_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.questions ADD CONSTRAINT questions_category_id_fkey FOREIGN KEY (category_id) REFERENCES uqi.categories(id);
ALTER TABLE uqi.reviewer_profiles ADD CONSTRAINT reviewer_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_player_id_fkey FOREIGN KEY (player_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_stage_id_fkey FOREIGN KEY (stage_id) REFERENCES uqi.game_stages(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_results ADD CONSTRAINT stage_attempt_results_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES uqi.stage_attempt_tickets(ticket_id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_game_code_fkey FOREIGN KEY (game_code) REFERENCES uqi.game_catalog(game_code) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_player_id_fkey FOREIGN KEY (player_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_attempt_tickets ADD CONSTRAINT stage_attempt_tickets_stage_id_fkey FOREIGN KEY (stage_id) REFERENCES uqi.game_stages(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_player_id_fkey FOREIGN KEY (player_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE uqi.stage_hint_events ADD CONSTRAINT stage_hint_events_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES uqi.stage_attempt_tickets(ticket_id) ON DELETE CASCADE;
ALTER TABLE uqi.verification_runs ADD CONSTRAINT verification_runs_question_id_fkey FOREIGN KEY (question_id) REFERENCES uqi.questions(id) ON DELETE CASCADE;
ALTER TABLE uqi.verification_runs ADD CONSTRAINT verification_runs_verifier_id_fkey FOREIGN KEY (verifier_id) REFERENCES uqi.reviewer_profiles(user_id) ON DELETE SET NULL;

-- Non-constraint indexes
CREATE INDEX audit_logs_actor_id_idx ON uqi.audit_logs USING btree (actor_id);
CREATE INDEX game_api_keys_created_by_idx ON uqi.game_api_keys USING btree (created_by);
CREATE INDEX game_api_keys_game_id_idx ON uqi.game_api_keys USING btree (game_id);
CREATE INDEX game_hint_policies_difficulty_idx ON uqi.game_hint_policies USING btree (difficulty);
CREATE INDEX game_stage_questions_stage_idx ON uqi.game_stage_questions USING btree (stage_id, slot_order);
CREATE INDEX game_stage_questions_question_id_idx ON uqi.game_stage_questions USING btree (question_id);
CREATE INDEX game_stages_status_idx ON uqi.game_stages USING btree (game_code, stage_status, stage_number);
CREATE INDEX game_stages_game_engine_idx ON uqi.game_stages USING btree (game_code, engine_code);
CREATE INDEX game_stages_target_difficulty_idx ON uqi.game_stages USING btree (target_difficulty);
CREATE INDEX generation_batches_category_id_idx ON uqi.generation_batches USING btree (category_id);
CREATE INDEX generation_jobs_batch_id_idx ON uqi.generation_jobs USING btree (batch_id);
CREATE INDEX generation_jobs_result_question_id_idx ON uqi.generation_jobs USING btree (result_question_id);
CREATE INDEX question_analytics_game_key_idx ON uqi.question_analytics USING btree (game_key);
CREATE INDEX question_content_revisions_changed_by_idx ON uqi.question_content_revisions USING btree (changed_by);
CREATE INDEX question_delivery_tickets_expiry_idx ON uqi.question_delivery_tickets USING btree (expires_at);
CREATE INDEX question_delivery_tickets_game_idx ON uqi.question_delivery_tickets USING btree (game_key, created_at DESC);
CREATE INDEX question_delivery_tickets_question_id_idx ON uqi.question_delivery_tickets USING btree (question_id);
CREATE INDEX difficulty_assessment_calibration_idx ON uqi.question_difficulty_assessments USING btree (calibration_status, sample_size);
CREATE INDEX question_difficulty_assessments_assessed_difficulty_idx ON uqi.question_difficulty_assessments USING btree (assessed_difficulty);
CREATE UNIQUE INDEX one_correct_option_per_question ON uqi.question_options USING btree (question_id) WHERE is_correct;
CREATE INDEX question_quality_latest_idx ON uqi.question_quality_checks USING btree (question_id, checked_at DESC);
CREATE INDEX question_reviews_question_id_idx ON uqi.question_reviews USING btree (question_id);
CREATE INDEX question_reviews_reviewer_id_idx ON uqi.question_reviews USING btree (reviewer_id);
CREATE INDEX question_sources_reliability_idx ON uqi.question_sources USING btree (question_id, reliability_score DESC);
CREATE INDEX question_tag_links_tag_id_idx ON uqi.question_tag_links USING btree (tag_id);
CREATE INDEX questions_feed_idx ON uqi.questions USING btree (category_id, difficulty, language, id) WHERE (status = 'approved'::uqi.question_status);
CREATE INDEX questions_status_idx ON uqi.questions USING btree (status, created_at DESC);
CREATE INDEX questions_exact_hash_idx ON uqi.questions USING btree (exact_hash) WHERE (exact_hash IS NOT NULL);
CREATE INDEX questions_text_trgm_idx ON uqi.questions USING gin (question_text uqi.gin_trgm_ops);
CREATE INDEX stage_attempt_results_player_idx ON uqi.stage_attempt_results USING btree (player_id, game_code, created_at DESC);
CREATE INDEX stage_attempt_results_game_code_idx ON uqi.stage_attempt_results USING btree (game_code);
CREATE INDEX stage_attempt_results_question_id_idx ON uqi.stage_attempt_results USING btree (question_id);
CREATE INDEX stage_attempt_results_stage_id_idx ON uqi.stage_attempt_results USING btree (stage_id);
CREATE INDEX stage_attempt_results_ticket_id_idx ON uqi.stage_attempt_results USING btree (ticket_id);
CREATE INDEX stage_attempt_tickets_player_idx ON uqi.stage_attempt_tickets USING btree (player_id, game_code, created_at DESC);
CREATE INDEX stage_attempt_tickets_expiry_idx ON uqi.stage_attempt_tickets USING btree (expires_at);
CREATE INDEX stage_attempt_tickets_game_code_idx ON uqi.stage_attempt_tickets USING btree (game_code);
CREATE INDEX stage_attempt_tickets_question_id_idx ON uqi.stage_attempt_tickets USING btree (question_id);
CREATE INDEX stage_attempt_tickets_stage_id_idx ON uqi.stage_attempt_tickets USING btree (stage_id);
CREATE INDEX stage_hint_events_player_idx ON uqi.stage_hint_events USING btree (player_id, created_at DESC);
CREATE INDEX verification_runs_question_id_idx ON uqi.verification_runs USING btree (question_id);
CREATE INDEX verification_runs_verifier_idx ON uqi.verification_runs USING btree (verifier_id, checked_at DESC);

-- Triggers
CREATE TRIGGER game_stage_question_guard BEFORE INSERT OR UPDATE ON uqi.game_stage_questions FOR EACH ROW EXECUTE FUNCTION uqi.validate_stage_question_placement();
CREATE TRIGGER question_answer_variants_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_answer_variants FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_difficulty_assessments_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_difficulty_assessments FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_hints_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_hints FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_options_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_options FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_sources_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_sources FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_tag_links_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_tag_links FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_translations_invalidation AFTER INSERT OR DELETE OR UPDATE ON uqi.question_translations FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_child_change();
CREATE TRIGGER question_unapproval_unpublishes_stages AFTER UPDATE OF status ON uqi.questions FOR EACH ROW EXECUTE FUNCTION uqi.unpublish_stages_when_question_invalidated();
CREATE TRIGGER questions_approval_guard BEFORE INSERT OR UPDATE OF status ON uqi.questions FOR EACH ROW EXECUTE FUNCTION uqi.guard_approved_status();
CREATE TRIGGER questions_content_invalidation BEFORE UPDATE ON uqi.questions FOR EACH ROW EXECUTE FUNCTION uqi.invalidate_approved_question_content();
CREATE TRIGGER questions_fingerprint_trigger BEFORE INSERT OR UPDATE OF question_text ON uqi.questions FOR EACH ROW EXECUTE FUNCTION uqi.set_question_fingerprints();

-- RLS state. The live schema intentionally has no direct policies.
ALTER TABLE uqi.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.difficulty_rubrics ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_api_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_engine_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_hint_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_integrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_stage_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_stages ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.game_worlds ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.generation_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.generation_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_analytics ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_answer_variants ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_content_revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_delivery_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_difficulty_assessments ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_hints ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_options ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_quality_checks ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_sources ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_tag_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_tags ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.question_translations ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.reviewer_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.stage_attempt_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.stage_attempt_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.stage_hint_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE uqi.verification_runs ENABLE ROW LEVEL SECURITY;

-- Schema/table/function permissions
GRANT USAGE ON SCHEMA uqi TO anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA uqi FROM anon, authenticated;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA uqi TO service_role;
GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA uqi TO service_role;


REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_assign_question_by_number(text, integer, uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_assign_question_by_number(text, integer, uuid, smallint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_assign_question_by_number(text, integer, uuid, smallint) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_assign_question_to_stage(uuid, uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_assign_question_to_stage(uuid, uuid, smallint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_assign_question_to_stage(uuid, uuid, smallint) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_create_question(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_create_question(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_create_question(jsonb) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_create_question_batch(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_create_question_batch(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_create_question_batch(jsonb) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_overview() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_overview() TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_overview() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_queue_question(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_queue_question(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_queue_question(uuid) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_record_verification(uuid, text, numeric, jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_record_verification(uuid, text, numeric, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_record_verification(uuid, text, numeric, jsonb) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_review_queue() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_review_queue() TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_review_queue() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_admin_stage_plan() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_admin_stage_plan() TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_admin_stage_plan() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_get_game_worlds(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_get_game_worlds(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_get_game_worlds(text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_get_question_hint(uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_get_question_hint(uuid, smallint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_get_question_hint(uuid, smallint) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_get_stage_bundle(text, integer, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_get_stage_bundle(text, integer, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_get_stage_bundle(text, integer, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_get_world_stages(text, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_get_world_stages(text, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_get_world_stages(text, integer) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_publish_stage(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_publish_stage(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_publish_stage(uuid) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_publish_stage_by_number(text, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_publish_stage_by_number(text, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_publish_stage_by_number(text, integer) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_review_question(uuid, text, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_review_question(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_review_question(uuid, text, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.uqi_submit_stage_answer(uuid, text, smallint, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.uqi_submit_stage_answer(uuid, text, smallint, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.uqi_submit_stage_answer(uuid, text, smallint, integer) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.consume_question_ticket(text, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.consume_question_ticket(text, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.get_admin_overview() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.get_admin_overview() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.guard_approved_status() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.invalidate_approved_question_child_change() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.invalidate_approved_question_child_change() TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.invalidate_approved_question_content() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.invalidate_approved_question_content() TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.normalize_question_text(text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.public_question_payload(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.public_question_payload(jsonb) TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.publish_game_stage(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.publish_game_stage(uuid) TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.publish_question(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.publish_question(uuid) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.record_question_attempt(uuid, text, boolean, smallint, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.record_question_attempt(uuid, text, boolean, smallint, integer) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.review_question(uuid, uuid, uqi.review_decision, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.review_question(uuid, uuid, uqi.review_decision, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.set_question_fingerprints() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.strip_private_answer_fields(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.strip_private_answer_fields(jsonb) TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.unpublish_stages_when_question_invalidated() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.unpublish_stages_when_question_invalidated() TO PUBLIC;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_assign_question_by_number(text, integer, uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_assign_question_by_number(text, integer, uuid, smallint) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_assign_question_to_stage(uuid, uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_assign_question_to_stage(uuid, uuid, smallint) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_create_question(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_create_question(jsonb) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_create_question_batch(jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_create_question_batch(jsonb) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_overview() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_overview() TO authenticated;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_overview() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_queue_question(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_queue_question(uuid) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_record_verification(uuid, text, numeric, jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_record_verification(uuid, text, numeric, jsonb) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_review_queue() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_review_queue() TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_admin_stage_plan() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_admin_stage_plan() TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_get_game_worlds(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_game_worlds(text) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_get_question_hint(uuid, smallint) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_question_hint(uuid, smallint) TO authenticated;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_question_hint(uuid, smallint) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_get_stage_bundle(text, integer, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_stage_bundle(text, integer, text) TO authenticated;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_stage_bundle(text, integer, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_get_world_stages(text, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_get_world_stages(text, integer) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_publish_stage_by_number(text, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_publish_stage_by_number(text, integer) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_publish_stage_for_reviewer(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_publish_stage_for_reviewer(uuid) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_review_question(uuid, uqi.review_decision, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_review_question(uuid, uqi.review_decision, text) TO authenticated;
GRANT EXECUTE ON FUNCTION uqi.uqi_review_question(uuid, uqi.review_decision, text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.uqi_submit_stage_answer(uuid, text, smallint, integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.uqi_submit_stage_answer(uuid, text, smallint, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION uqi.uqi_submit_stage_answer(uuid, text, smallint, integer) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.validate_question_for_approval(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.validate_question_for_approval(uuid) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION uqi.validate_stage_question_placement() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION uqi.validate_stage_question_placement() TO PUBLIC;

commit;
