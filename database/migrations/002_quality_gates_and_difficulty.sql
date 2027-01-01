-- UQI quality gates, difficulty calibration, reviewer qualifications and safe publishing.
create extension if not exists pg_trgm;

alter table uqi.questions
  add column if not exists as_of_at timestamptz,
  add column if not exists valid_until timestamptz,
  add column if not exists ambiguity_notes text,
  add column if not exists canonical_fact text;

alter table uqi.question_sources
  add column if not exists reliability_score numeric(3,2) not null default 0.50
    check (reliability_score between 0 and 1),
  add column if not exists source_checked_at timestamptz;

alter table uqi.game_integrations
  add column if not exists allowed_languages text[] not null default array['ar','en'],
  add column if not exists rate_limit_per_minute integer not null default 120
    check (rate_limit_per_minute between 1 and 10000);

create table if not exists uqi.reviewer_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  expertise_categories text[] not null default '{}',
  is_qualified boolean not null default false,
  qualification_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists uqi.question_answer_variants (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  answer_text text not null check (length(trim(answer_text)) > 0),
  created_at timestamptz not null default now(),
  unique(question_id, answer_text)
);

create table if not exists uqi.difficulty_rubrics (
  difficulty smallint primary key check (difficulty between 1 and 5),
  label_ar text not null,
  label_en text not null,
  description_ar text not null,
  min_reasoning_steps smallint not null,
  max_reasoning_steps smallint not null,
  target_success_min numeric(4,3) not null,
  target_success_max numeric(4,3) not null,
  check (min_reasoning_steps <= max_reasoning_steps),
  check (target_success_min between 0 and 1 and target_success_max between 0 and 1),
  check (target_success_min <= target_success_max)
);

insert into uqi.difficulty_rubrics
  (difficulty,label_ar,label_en,description_ar,min_reasoning_steps,max_reasoning_steps,target_success_min,target_success_max)
values
  (1,'سهل جداً','Very easy','استدعاء مباشر لمعلومة شائعة أو خطوة واحدة واضحة.',0,1,0.80,0.97),
  (2,'سهل','Easy','فهم مباشر أو استنتاج واحد اعتماداً على معرفة مألوفة.',1,2,0.68,0.88),
  (3,'متوسط','Medium','ربط معلومتين أو تنفيذ خطوتين إلى ثلاث خطوات تفكير.',2,3,0.48,0.72),
  (4,'صعب','Hard','تحليل عدة قرائن أو دمج أكثر من مفهوم مع خطوات متعددة.',3,5,0.28,0.55),
  (5,'صعب جداً','Very hard','استدلال مركب أو معرفة متخصصة أو حل متعدد القيود.',4,8,0.10,0.35)
on conflict (difficulty) do update set
  label_ar=excluded.label_ar, label_en=excluded.label_en,
  description_ar=excluded.description_ar,
  min_reasoning_steps=excluded.min_reasoning_steps,
  max_reasoning_steps=excluded.max_reasoning_steps,
  target_success_min=excluded.target_success_min,
  target_success_max=excluded.target_success_max;

create table if not exists uqi.question_difficulty_assessments (
  question_id uuid primary key references uqi.questions(id) on delete cascade,
  assessed_difficulty smallint not null references uqi.difficulty_rubrics(difficulty),
  reasoning_steps smallint not null check (reasoning_steps between 0 and 20),
  rationale text not null check (length(trim(rationale)) >= 20),
  assumed_knowledge text,
  estimated_success_rate numeric(4,3) check (estimated_success_rate between 0 and 1),
  observed_success_rate numeric(4,3) check (observed_success_rate between 0 and 1),
  sample_size integer not null default 0 check (sample_size >= 0),
  median_response_ms integer check (median_response_ms is null or median_response_ms >= 0),
  calibration_status text not null default 'initial'
    check (calibration_status in ('initial','calibrated','review_required')),
  assessed_at timestamptz not null default now()
);

create table if not exists uqi.question_quality_checks (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  passed boolean not null,
  score numeric(4,3) check (score between 0 and 1),
  checks jsonb not null default '{}'::jsonb,
  errors jsonb not null default '[]'::jsonb,
  checked_at timestamptz not null default now()
);

create table if not exists uqi.question_tags (
  id uuid primary key default gen_random_uuid(),
  tag text not null unique,
  language text not null check (language in ('ar','en'))
);

create table if not exists uqi.question_tag_links (
  question_id uuid not null references uqi.questions(id) on delete cascade,
  tag_id uuid not null references uqi.question_tags(id) on delete cascade,
  primary key(question_id, tag_id)
);

create table if not exists uqi.question_content_revisions (
  id bigint generated always as identity primary key,
  question_id uuid not null references uqi.questions(id) on delete cascade,
  content_version integer not null,
  snapshot jsonb not null,
  changed_by uuid references auth.users(id),
  change_reason text,
  created_at timestamptz not null default now(),
  unique(question_id, content_version)
);

create table if not exists uqi.game_api_keys (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references uqi.game_integrations(id) on delete cascade,
  key_prefix text not null,
  key_hash text not null unique,
  created_at timestamptz not null default now(),
  expires_at timestamptz,
  revoked_at timestamptz,
  last_used_at timestamptz,
  created_by uuid references auth.users(id)
);

create index if not exists questions_text_trgm_idx
  on uqi.questions using gin (question_text gin_trgm_ops);
create index if not exists question_sources_reliability_idx
  on uqi.question_sources(question_id, reliability_score desc);
create index if not exists difficulty_assessment_calibration_idx
  on uqi.question_difficulty_assessments(calibration_status, sample_size);
create index if not exists question_quality_latest_idx
  on uqi.question_quality_checks(question_id, checked_at desc);

create or replace function uqi.normalize_question_text(p_text text)
returns text
language sql immutable
as $$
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
$$;

create or replace function uqi.set_question_fingerprints()
returns trigger
language plpgsql
set search_path = uqi, public
as $$
begin
  new.exact_hash := digest(uqi.normalize_question_text(new.question_text), 'sha256');
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists questions_fingerprint_trigger on uqi.questions;
create trigger questions_fingerprint_trigger
before insert or update of question_text on uqi.questions
for each row execute function uqi.set_question_fingerprints();

create or replace function uqi.validate_question_for_approval(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public
as $$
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
$$;

create or replace function uqi.publish_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public
as $$
declare
  v_result jsonb;
begin
  v_result := uqi.validate_question_for_approval(p_question_id);
  if coalesce((v_result->>'valid')::boolean,false) is not true then
    return jsonb_build_object('published',false,'validation',v_result);
  end if;
  perform set_config('uqi.publish_gate','passed',true);
  update uqi.questions
    set status='approved', approved_at=now(), verified_at=coalesce(verified_at,now()), updated_at=now()
    where id=p_question_id;
  return jsonb_build_object('published',true,'question_id',p_question_id);
end;
$$;

create or replace function uqi.guard_approved_status()
returns trigger
language plpgsql
set search_path = uqi, public
as $$
begin
  if new.status='approved'
     and (tg_op='INSERT' or old.status is distinct from 'approved')
     and current_setting('uqi.publish_gate',true) is distinct from 'passed' then
    raise exception 'Questions must pass uqi.publish_question before approval';
  end if;
  return new;
end;
$$;

drop trigger if exists questions_approval_guard on uqi.questions;
create trigger questions_approval_guard
before insert or update of status on uqi.questions
for each row execute function uqi.guard_approved_status();

revoke all on function uqi.validate_question_for_approval(uuid) from public, anon, authenticated;
revoke all on function uqi.publish_question(uuid) from public, anon, authenticated;
grant execute on function uqi.validate_question_for_approval(uuid) to service_role;
grant execute on function uqi.publish_question(uuid) to service_role;

do $$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='uqi'
      and tablename in (
        'reviewer_profiles','question_answer_variants','difficulty_rubrics',
        'question_difficulty_assessments','question_quality_checks',
        'question_tags','question_tag_links','question_content_revisions','game_api_keys'
      )
  loop
    execute format('alter table uqi.%I enable row level security',t.tablename);
    execute format('revoke all on table uqi.%I from public, anon, authenticated',t.tablename);
    execute format('grant all on table uqi.%I to service_role',t.tablename);
  end loop;
end $$;

grant usage, select on all sequences in schema uqi to service_role;
alter default privileges in schema uqi revoke all on tables from public, anon, authenticated;
alter default privileges in schema uqi grant all on tables to service_role;
