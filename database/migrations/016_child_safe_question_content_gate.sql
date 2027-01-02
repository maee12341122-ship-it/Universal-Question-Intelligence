-- Enforce child-learning metadata and reviewer expertise inside PostgreSQL.
-- This is additive: it does not modify legacy stage rows, player data, XP, coins, or progress.

create or replace function uqi.child_question_quality_issues(
  p_target_audience text,
  p_content_safety_status text,
  p_is_sensitive boolean,
  p_age_min smallint,
  p_age_max smallint,
  p_content_theme text,
  p_curriculum_tag text,
  p_question_payload jsonb
)
returns jsonb
language plpgsql
immutable
set search_path to 'pg_catalog', 'uqi'
as $function$
declare
  v_errors jsonb := '[]'::jsonb;
  v_age_band text;
  v_band_min integer;
  v_band_max integer;
  v_field text;
begin
  if p_target_audience not in ('children','family') then
    v_errors := v_errors || jsonb_build_array('child_audience_required');
  end if;
  if p_content_safety_status is distinct from 'approved' then
    v_errors := v_errors || jsonb_build_array('child_safety_approval_required');
  end if;
  if coalesce(p_is_sensitive,true) then
    v_errors := v_errors || jsonb_build_array('sensitive_content_not_allowed_for_children');
  end if;
  if p_age_min is null or p_age_max is null
     or p_age_min < 3 or p_age_max > 14 or p_age_min > p_age_max then
    v_errors := v_errors || jsonb_build_array('child_age_range_must_be_within_3_to_14');
  end if;
  if length(trim(coalesce(p_content_theme,''))) < 2 then
    v_errors := v_errors || jsonb_build_array('child_content_theme_required');
  end if;
  if length(trim(coalesce(p_curriculum_tag,''))) < 2 then
    v_errors := v_errors || jsonb_build_array('child_curriculum_tag_required');
  end if;
  if jsonb_typeof(coalesce(p_question_payload,'null'::jsonb)) <> 'object' then
    v_errors := v_errors || jsonb_build_array('child_learning_payload_required');
    return v_errors;
  end if;

  foreach v_field in array array[
    'learningObjective','skill','ageBand','cognitiveProcess','misconceptionTargeted'
  ] loop
    if length(trim(coalesce(p_question_payload->>v_field,''))) < 3 then
      v_errors := v_errors || jsonb_build_array('child_learning_metadata_missing:' || v_field);
    end if;
  end loop;

  v_age_band := p_question_payload->>'ageBand';
  case v_age_band
    when '3-5' then v_band_min := 3; v_band_max := 5;
    when '6-8' then v_band_min := 6; v_band_max := 8;
    when '9-11' then v_band_min := 9; v_band_max := 11;
    when '12-14' then v_band_min := 12; v_band_max := 14;
    else
      v_band_min := null;
      v_band_max := null;
      v_errors := v_errors || jsonb_build_array('child_age_band_invalid');
  end case;

  if v_band_min is not null and p_age_min is not null and p_age_max is not null
     and (p_age_min < v_band_min or p_age_max > v_band_max) then
    v_errors := v_errors || jsonb_build_array('child_age_range_does_not_match_age_band');
  end if;

  return v_errors;
end;
$function$;

create or replace function uqi.validate_question_for_approval(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'uqi', 'public'
as $function$
declare
  q uqi.questions%rowtype;
  v_errors jsonb := '[]'::jsonb;
  v_count integer;
  v_correct integer;
  v_review_id uuid;
  v_review_decision uqi.review_decision;
  v_reviewer uuid;
  v_latest_verifier uuid;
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
    where question_id=q.id
      and coalesce(source_url,'')=''
      and length(trim(coalesce(evidence_excerpt,''))) < 20
  ) then
    v_errors := v_errors || jsonb_build_array('source_must_include_traceable_url_or_meaningful_evidence');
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

  if q.target_audience in ('children','family') then
    v_errors := v_errors || uqi.child_question_quality_issues(
      q.target_audience,q.content_safety_status,q.is_sensitive,
      q.age_min,q.age_max,q.content_theme,q.curriculum_tag,q.question_payload
    );
  end if;

  select verdict, confidence, verifier_id
    into v_latest_verdict, v_latest_confidence, v_latest_verifier
  from uqi.verification_runs where question_id=q.id
  order by checked_at desc limit 1;
  if v_latest_verdict is distinct from 'pass' or coalesce(v_latest_confidence,0) < 0.90 then
    v_errors := v_errors || jsonb_build_array('latest_verification_must_pass_at_90_percent_or_higher');
  end if;

  if q.target_audience in ('children','family') and not exists (
    select 1 from uqi.reviewer_profiles
    where user_id=v_latest_verifier and is_qualified
      and ('all'=any(expertise_categories) or 'child_safety'=any(expertise_categories))
  ) then
    v_errors := v_errors || jsonb_build_array('qualified_child_safety_verifier_required');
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
  if q.target_audience in ('children','family') and not exists (
    select 1 from uqi.reviewer_profiles
    where user_id=v_reviewer and is_qualified
      and ('all'=any(expertise_categories) or 'child_safety'=any(expertise_categories))
  ) then
    v_errors := v_errors || jsonb_build_array('qualified_child_safety_approver_required');
  end if;
  if v_latest_verifier is not null and v_latest_verifier=v_reviewer then
    v_errors := v_errors || jsonb_build_array('independent_reviewer_required');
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
$function$;

create or replace function uqi.uqi_admin_record_verification(
  p_question_id uuid,
  p_verdict text,
  p_confidence numeric,
  p_findings jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path to 'pg_catalog', 'uqi', 'auth', 'public'
as $function$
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
  if v_question.target_audience in ('children','family')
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
$function$;

create or replace function uqi.review_question(
  p_question_id uuid,
  p_reviewer_id uuid,
  p_decision uqi.review_decision,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'pg_catalog', 'uqi', 'public'
as $function$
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
    if not (v_expertise && array['islamic','islamic_studies'] or 'all'=any(v_expertise)) then
      raise exception 'islamic_reviewer_expertise_required';
    end if;
  elsif not (v_category=any(v_expertise) or 'all'=any(v_expertise)) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;

  if p_decision='approve' and v_question.target_audience in ('children','family')
     and not ('all'=any(v_expertise) or 'child_safety'=any(v_expertise)) then
    raise exception 'child_safety_approver_expertise_required';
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
$function$;

create or replace function uqi.uqi_admin_assign_question_to_stage(
  p_stage_id uuid,
  p_question_id uuid,
  p_slot_order smallint default 1
)
returns jsonb
language plpgsql
security definer
set search_path to 'pg_catalog', 'uqi', 'auth', 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_stage uqi.game_stages%rowtype;
  v_question uqi.questions%rowtype;
  v_child_errors jsonb;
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

  if v_stage.game_code='little_genius' then
    v_child_errors := uqi.child_question_quality_issues(
      v_question.target_audience,v_question.content_safety_status,v_question.is_sensitive,
      v_question.age_min,v_question.age_max,v_question.content_theme,
      v_question.curriculum_tag,v_question.question_payload
    );
    if jsonb_array_length(v_child_errors)>0 then
      raise exception 'little_genius_child_gate_failed:%',v_child_errors::text;
    end if;
  end if;

  if v_question.language<>v_stage.language then
    raise exception 'question_language_does_not_match_stage_language';
  end if;
  if v_stage.target_difficulty is not null and v_question.difficulty<>v_stage.target_difficulty then
    raise exception 'question_difficulty_does_not_match_stage_target';
  end if;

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
$function$;

create or replace function uqi.publish_game_stage(p_stage_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'uqi', 'public', 'pg_catalog'
as $function$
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

  select count(*),count(distinct sq.question_id),
         count(*) filter (where q.status <> 'approved'
          or q.valid_until is not null and q.valid_until < now()
          or (v_stage.game_code='little_genius' and (
            jsonb_array_length(uqi.child_question_quality_issues(
              q.target_audience,q.content_safety_status,q.is_sensitive,q.age_min,q.age_max,
              q.content_theme,q.curriculum_tag,q.question_payload
            )) > 0
          )))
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
    return jsonb_build_object('published',false,'errors',jsonb_build_array('unapproved_expired_or_child_unsafe_questions'));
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
$function$;

revoke all on function uqi.child_question_quality_issues(text,text,boolean,smallint,smallint,text,text,jsonb) from public, anon, authenticated;
