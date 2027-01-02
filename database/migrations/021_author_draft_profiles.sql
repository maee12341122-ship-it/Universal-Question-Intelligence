-- 021: separate trusted draft authors from qualified verifiers/reviewers.
-- Author profiles are provisioned only by a trusted service-role operator.
-- This grants draft creation only; it does not grant verification, safety approval,
-- domain review, stage assignment, or publication.

create table if not exists uqi.author_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  can_create_drafts boolean not null default true,
  is_active boolean not null default true,
  granted_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table uqi.author_profiles enable row level security;
revoke all on table uqi.author_profiles from public, anon, authenticated;
grant all on table uqi.author_profiles to service_role;

comment on table uqi.author_profiles is
  'Trusted author allowlist. Only service_role may provision or revoke draft-author access; rows do not confer reviewer or publisher privileges.';

create or replace function uqi.uqi_admin_create_question(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_author_allowed boolean;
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

  select exists(
    select 1 from uqi.author_profiles
    where user_id=v_uid and can_create_drafts=true and is_active=true
  ) into v_author_allowed;
  if not v_author_allowed then raise exception 'author_not_authorized'; end if;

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
  if v_difficulty not between 1 and 5 then
    raise exception 'difficulty_must_be_1_to_5';
  end if;

  v_audience := coalesce(p_payload->>'targetAudience','general');
  if v_audience not in ('general','children','family') then
    raise exception 'invalid_target_audience';
  end if;

  -- Authors cannot decide child-safety status. Every new record is forced to
  -- unreviewed; only a separate qualified safety reviewer can approve it.
  if coalesce(p_payload->>'contentSafetyStatus','unreviewed') <> 'unreviewed' then
    raise exception 'author_cannot_set_safety_decision';
  end if;
  v_safety := 'unreviewed';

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
    'authorized_author',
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
    jsonb_build_object('category',p_payload->>'category','difficulty',v_difficulty,'authorRole','authorized_author'));

  return jsonb_build_object('created',true,'questionId',v_question_id,'status','draft');
end;
$function$;

create or replace function uqi.uqi_admin_create_question_batch(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_item jsonb;
  v_result jsonb;
  v_results jsonb := '[]'::jsonb;
  v_created integer := 0;
  v_failed integer := 0;
  v_index integer := 0;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if not exists(
    select 1 from uqi.author_profiles
    where user_id=v_uid and can_create_drafts=true and is_active=true
  ) then raise exception 'author_not_authorized'; end if;
  if jsonb_typeof(p_payload)<>'array' then
    raise exception 'batch_payload_must_be_array';
  end if;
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
$function$;

revoke all on function uqi.uqi_admin_create_question(jsonb) from public,anon;
revoke all on function uqi.uqi_admin_create_question_batch(jsonb) from public,anon;
grant execute on function uqi.uqi_admin_create_question(jsonb) to authenticated;
grant execute on function uqi.uqi_admin_create_question_batch(jsonb) to authenticated;

-- Public API wrappers remain authenticated-only and delegate to the guarded
-- SECURITY DEFINER functions above.
revoke all on function public.uqi_admin_create_question(jsonb) from public,anon;
revoke all on function public.uqi_admin_create_question_batch(jsonb) from public,anon;
grant execute on function public.uqi_admin_create_question(jsonb) to authenticated;
grant execute on function public.uqi_admin_create_question_batch(jsonb) to authenticated;
