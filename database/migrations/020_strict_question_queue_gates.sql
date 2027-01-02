-- 020: strengthen draft queue gates and require safety approval before domain review.
-- This also makes source evidence and time-sensitive validity explicit.

-- Enforce exact fingerprint uniqueness across both games, including concurrent imports.
-- Audit existing fingerprints before applying this index to a non-empty production bank.
create unique index if not exists questions_exact_hash_unique_idx
  on uqi.questions(exact_hash) where exact_hash is not null;

create or replace function uqi.uqi_admin_queue_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_question uqi.questions%rowtype;
  v_category text;
  v_errors jsonb := '[]'::jsonb;
  v_count integer;
  v_correct integer;
  v_option_unique integer;
  v_source_score numeric;
  v_payload jsonb;
  v_item_count integer;
  v_item_unique integer;
  v_left_count integer;
  v_right_count integer;
  v_left_unique integer;
  v_right_unique integer;
  v_answer_count integer;
  v_answer_unique integer;
begin
  if v_uid is null or not exists(
    select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true
  ) then raise exception 'reviewer_not_authorized'; end if;

  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('draft','needs_update') then
    raise exception 'question_not_queueable';
  end if;

  select code into v_category from uqi.categories
  where id=v_question.category_id and active=true;
  if v_category is null then
    v_errors := v_errors || jsonb_build_array('active_category_required');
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
    select count(*),count(distinct lower(trim(option_text))),
      count(*) filter(where is_correct)
      into v_count,v_option_unique,v_correct
    from uqi.question_options where question_id=p_question_id;
    if v_count<>4 then
      v_errors := v_errors || jsonb_build_array('multiple_choice_requires_four_options');
    end if;
    if v_option_unique<>4 then
      v_errors := v_errors || jsonb_build_array('multiple_choice_options_must_be_distinct');
    end if;
    if v_correct<>1 then
      v_errors := v_errors || jsonb_build_array('multiple_choice_requires_one_correct_option');
    end if;
    if not exists(
      select 1 from uqi.question_options
      where question_id=p_question_id and is_correct
        and lower(trim(option_text))=lower(trim(v_question.correct_answer))
    ) then
      v_errors := v_errors || jsonb_build_array('answer_option_mismatch');
    end if;
  elsif v_question.question_type='true_false' then
    select count(*),count(distinct lower(trim(option_text))),
      count(*) filter(where is_correct)
      into v_count,v_option_unique,v_correct
    from uqi.question_options where question_id=p_question_id;
    if v_count<>2 or v_option_unique<>2 or v_correct<>1 then
      v_errors := v_errors || jsonb_build_array('true_false_requires_two_distinct_options_and_one_correct');
    end if;
    if lower(trim(v_question.correct_answer)) not in ('صح','صحيح','خطأ','خاطئ','true','false') then
      v_errors := v_errors || jsonb_build_array('true_false_answer_must_be_boolean');
    end if;
    if not exists(
      select 1 from uqi.question_options
      where question_id=p_question_id and is_correct
        and lower(trim(option_text))=lower(trim(v_question.correct_answer))
    ) then
      v_errors := v_errors || jsonb_build_array('true_false_answer_option_mismatch');
    end if;
  end if;

  select count(*),count(distinct lower(trim(hint_text)))
    into v_count,v_correct
  from uqi.question_hints where question_id=p_question_id;
  if v_count<>3 or v_correct<>3 then
    v_errors := v_errors || jsonb_build_array('three_distinct_hints_required');
  end if;

  select count(*),min(reliability_score)
    into v_count,v_source_score
  from uqi.question_sources where question_id=p_question_id;
  if v_count=0 or v_source_score<0.65 then
    v_errors := v_errors || jsonb_build_array('reliable_source_required');
  end if;
  if exists(
    select 1 from uqi.question_sources
    where question_id=p_question_id
      and coalesce(trim(evidence_excerpt),'')=''
  ) then
    v_errors := v_errors || jsonb_build_array('source_evidence_required');
  end if;
  if v_category<>'puzzles' and exists(
    select 1 from uqi.question_sources
    where question_id=p_question_id and coalesce(trim(source_url),'')=''
  ) then
    v_errors := v_errors || jsonb_build_array('external_source_url_required');
  end if;

  if v_question.is_time_sensitive or v_category='football' then
    if v_question.as_of_at is null or v_question.valid_until is null
      or v_question.valid_until<=v_question.as_of_at
      or v_question.valid_until<=now() then
      v_errors := v_errors || jsonb_build_array('time_sensitive_fact_requires_valid_dates');
    end if;
  end if;

  if v_question.target_audience in ('children','family') and (
    v_question.content_safety_status<>'approved' or v_question.is_sensitive
  ) then
    v_errors := v_errors || jsonb_build_array('independent_child_safety_approval_required');
  end if;
  if v_question.target_audience='children' and (
    v_question.age_min is null or v_question.age_max is null
    or v_question.age_min<6 or v_question.age_max>14
    or v_question.age_min>v_question.age_max
  ) then
    v_errors := v_errors || jsonb_build_array('valid_child_age_band_required');
  end if;

  if not exists(
    select 1 from uqi.question_difficulty_assessments a
    join uqi.difficulty_rubrics d on d.difficulty=a.assessed_difficulty
    where a.question_id=p_question_id
      and a.assessed_difficulty=v_question.difficulty
      and a.reasoning_steps between d.min_reasoning_steps and d.max_reasoning_steps
      and a.estimated_success_rate between d.target_success_min and d.target_success_max
      and length(trim(a.rationale))>=20
  ) then
    v_errors := v_errors || jsonb_build_array('difficulty_assessment_missing_or_inconsistent');
  end if;

  v_payload := coalesce(v_question.question_payload,'{}'::jsonb);
  if jsonb_typeof(v_payload)<>'object'
    or uqi.public_question_payload(v_payload) is distinct from v_payload then
    v_errors := v_errors || jsonb_build_array('question_payload_invalid_or_contains_answer_key');
  else
    if v_payload->>'interactionMode'='matching' then
      if v_question.question_type not in ('short_answer','logic_puzzle')
        or jsonb_typeof(v_payload->'leftItems')<>'array'
        or jsonb_typeof(v_payload->'rightItems')<>'array' then
        v_errors := v_errors || jsonb_build_array('matching_payload_required');
      else
        select count(*),count(distinct value->>'id')
          into v_left_count,v_left_unique
        from jsonb_array_elements(v_payload->'leftItems');
        select count(*),count(distinct value->>'id')
          into v_right_count,v_right_unique
        from jsonb_array_elements(v_payload->'rightItems');
        select count(*),count(distinct split_part(pair,'=',1)),
          count(distinct split_part(pair,'=',2))
          into v_answer_count,v_item_unique,v_answer_unique
        from regexp_split_to_table(v_question.correct_answer,',') as answer_pairs(pair)
        where position('=' in pair)>0;
        if v_left_count<2 or v_left_count<>v_right_count
          or v_left_count<>v_left_unique or v_right_count<>v_right_unique
          or v_answer_count<>v_left_count or v_item_unique<>v_left_count
          or v_answer_unique<>v_right_count
          or exists(select 1 from jsonb_array_elements(v_payload->'leftItems') x
            where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='')
          or exists(select 1 from jsonb_array_elements(v_payload->'rightItems') x
            where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='') then
          v_errors := v_errors || jsonb_build_array('matching_payload_or_answer_invalid');
        end if;
      end if;
    elsif v_payload->>'interactionMode' in ('sequence','word_order') then
      if v_question.question_type not in ('short_answer','logic_puzzle')
        or jsonb_typeof(v_payload->'items')<>'array' then
        v_errors := v_errors || jsonb_build_array('sequence_payload_required');
      else
        select count(*),count(distinct value->>'id')
          into v_item_count,v_item_unique
        from jsonb_array_elements(v_payload->'items');
        select count(*),count(distinct trim(part))
          into v_answer_count,v_answer_unique
        from regexp_split_to_table(v_question.correct_answer,',') as answer_parts(part);
        if v_item_count<2 or v_item_count<>v_item_unique
          or v_answer_count<>v_item_count or v_answer_unique<>v_item_count
          or exists(select 1 from jsonb_array_elements(v_payload->'items') x
            where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='')
          or exists(
            select 1 from regexp_split_to_table(v_question.correct_answer,',') as answer_parts(part)
            where not exists(select 1 from jsonb_array_elements(v_payload->'items') x
              where x->>'id'=trim(part))
          ) then
          v_errors := v_errors || jsonb_build_array('sequence_payload_or_answer_invalid');
        end if;
      end if;
    end if;
  end if;

  if exists(
    select 1 from uqi.questions q
    where q.id<>p_question_id and q.status in ('pending_review','verified','approved')
      and (q.exact_hash=v_question.exact_hash
        or similarity(q.question_text,v_question.question_text)>=0.82)
  ) then
    v_errors := v_errors || jsonb_build_array('possible_duplicate_requires_review');
  end if;

  if jsonb_array_length(v_errors)>0 then
    return jsonb_build_object('queued',false,'errors',v_errors);
  end if;

  update uqi.questions set status='pending_review',updated_at=now()
  where id=p_question_id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id)
  values(v_uid,'question_queued_for_review','question',p_question_id::text);

  return jsonb_build_object('queued',true,'questionId',p_question_id);
end;
$function$;

-- Keep the SECURITY DEFINER queue RPC behind authenticated reviewer checks.
revoke all on function uqi.uqi_admin_queue_question(uuid) from public,anon;
grant execute on function uqi.uqi_admin_queue_question(uuid) to authenticated;
