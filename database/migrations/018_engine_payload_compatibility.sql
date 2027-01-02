-- 018: enforce engine/question payload compatibility before stage assignment.
-- Additive migration; apply only after review, backup and staging validation.

create or replace function uqi.uqi_admin_assign_question_to_stage(
  p_stage_id uuid,
  p_question_id uuid,
  p_slot_order smallint default 1
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_stage uqi.game_stages%rowtype;
  v_game uqi.game_catalog%rowtype;
  v_question uqi.questions%rowtype;
  v_left_count integer;
  v_right_count integer;
  v_left_unique integer;
  v_right_unique integer;
  v_item_count integer;
  v_item_unique integer;
  v_answer_count integer;
  v_answer_left_unique integer;
  v_answer_right_unique integer;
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

  select * into v_game from uqi.game_catalog
  where game_code=v_stage.game_code and active=true;
  if not found then raise exception 'game_not_active'; end if;

  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status<>'approved' then raise exception 'question_not_approved'; end if;
  if v_question.language<>v_stage.language then raise exception 'question_language_mismatch'; end if;
  if v_question.valid_until is not null and v_question.valid_until<=now() then
    raise exception 'question_evidence_expired';
  end if;
  if abs(v_question.difficulty-v_stage.target_difficulty)>1 then
    raise exception 'question_difficulty_out_of_stage_range';
  end if;
  if v_game.target_audience='children'
    and v_question.target_audience not in ('children','family') then
    raise exception 'game_audience_mismatch';
  end if;
  if v_question.target_audience in ('children','family') and (
    v_question.content_safety_status<>'approved' or v_question.is_sensitive
  ) then
    raise exception 'child_safety_approval_required';
  end if;
  if v_question.target_audience='children' and (
    v_question.age_min is null or v_question.age_max is null
    or v_question.age_min<6 or v_question.age_max>14
    or v_question.age_min>v_question.age_max
  ) then
    raise exception 'child_age_band_required';
  end if;

  -- The player-facing payload must contain no answer-bearing keys.
  if uqi.public_question_payload(v_question.question_payload)
      is distinct from coalesce(v_question.question_payload,'{}'::jsonb) then
    raise exception 'private_answer_key_in_question_payload';
  end if;

  if v_stage.engine_mode='matching' then
    if v_question.question_type not in ('short_answer','logic_puzzle')
      or v_question.question_payload->>'interactionMode'<>'matching'
      or jsonb_typeof(v_question.question_payload->'leftItems')<>'array'
      or jsonb_typeof(v_question.question_payload->'rightItems')<>'array' then
      raise exception 'matching_payload_required';
    end if;

    select count(*),count(distinct value->>'id')
      into v_left_count,v_left_unique
    from jsonb_array_elements(v_question.question_payload->'leftItems');
    select count(*),count(distinct value->>'id')
      into v_right_count,v_right_unique
    from jsonb_array_elements(v_question.question_payload->'rightItems');

    if v_left_count<2 or v_left_count<>v_right_count
      or v_left_count<>v_left_unique or v_right_count<>v_right_unique
      or exists(select 1 from jsonb_array_elements(v_question.question_payload->'leftItems') x
        where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='')
      or exists(select 1 from jsonb_array_elements(v_question.question_payload->'rightItems') x
        where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='') then
      raise exception 'matching_payload_invalid';
    end if;

    select count(*),count(distinct split_part(pair,'=',1)),
      count(distinct split_part(pair,'=',2))
      into v_answer_count,v_answer_left_unique,v_answer_right_unique
    from regexp_split_to_table(v_question.correct_answer,',') as answer_pairs(pair)
    where position('=' in pair)>0;

    if v_answer_count<>v_left_count
      or v_answer_left_unique<>v_left_count
      or v_answer_right_unique<>v_right_count
      or exists(
        select 1 from jsonb_array_elements(v_question.question_payload->'leftItems') li
        where not exists(
          select 1 from regexp_split_to_table(v_question.correct_answer,',') as answer_pairs(pair)
          where split_part(pair,'=',1)=li->>'id'
        )
      )
      or exists(
        select 1 from jsonb_array_elements(v_question.question_payload->'rightItems') ri
        where not exists(
          select 1 from regexp_split_to_table(v_question.correct_answer,',') as answer_pairs(pair)
          where split_part(pair,'=',2)=ri->>'id'
        )
      ) then
      raise exception 'matching_answer_mapping_invalid';
    end if;

  elsif v_stage.engine_mode in ('sequence','word_order') then
    if v_question.question_type not in ('short_answer','logic_puzzle')
      or v_question.question_payload->>'interactionMode'<>v_stage.engine_mode
      or jsonb_typeof(v_question.question_payload->'items')<>'array' then
      raise exception 'sequence_payload_required';
    end if;

    select count(*),count(distinct value->>'id')
      into v_item_count,v_item_unique
    from jsonb_array_elements(v_question.question_payload->'items');
    if v_item_count<2 or v_item_count<>v_item_unique
      or exists(select 1 from jsonb_array_elements(v_question.question_payload->'items') x
        where coalesce(trim(x->>'id'),'')='' or coalesce(trim(x->>'text'),'')='') then
      raise exception 'sequence_payload_invalid';
    end if;

    select count(*),count(distinct trim(part))
      into v_answer_count,v_answer_left_unique
    from regexp_split_to_table(v_question.correct_answer,',') as answer_parts(part);
    if v_answer_count<>v_item_count or v_answer_left_unique<>v_item_count
      or exists(
        select 1 from regexp_split_to_table(v_question.correct_answer,',') as answer_parts(part)
        where not exists(
          select 1 from jsonb_array_elements(v_question.question_payload->'items') item
          where item->>'id'=trim(part)
        )
      ) then
      raise exception 'sequence_answer_order_invalid';
    end if;

  elsif v_stage.engine_mode='multiple_choice' then
    if v_question.question_type not in ('multiple_choice','true_false') then
      raise exception 'multiple_choice_question_type_required';
    end if;

  elsif v_stage.engine_mode='short_answer' then
    if v_question.question_type not in ('short_answer','logic_puzzle') then
      raise exception 'short_answer_question_type_required';
    end if;

  elsif v_stage.engine_mode='logic_puzzle' then
    if v_question.question_type not in ('logic_puzzle','short_answer') then
      raise exception 'logic_puzzle_question_type_required';
    end if;

  else
    raise exception 'unsupported_stage_interaction_mode';
  end if;

  if exists(
    select 1 from uqi.game_stage_questions sq
    where sq.question_id=p_question_id
  ) then
    if exists(
      select 1 from uqi.game_stage_questions sq
      where sq.question_id=p_question_id and sq.game_code=v_stage.game_code
    ) then
      raise exception 'question_already_assigned_in_game';
    else
      raise exception 'question_cannot_be_shared_between_games';
    end if;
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
    jsonb_build_object(
      'questionId',p_question_id,'slotOrder',p_slot_order,
      'gameCode',v_stage.game_code,'engine',v_stage.engine_code,
      'engineMode',v_stage.engine_mode
    ));

  return jsonb_build_object(
    'assigned',true,'stageId',p_stage_id,'questionId',p_question_id,
    'engine',v_stage.engine_code,'engineMode',v_stage.engine_mode
  );
end;
$function$;

-- Keep the SECURITY DEFINER assignment RPC behind authenticated reviewer checks.
revoke all on function uqi.uqi_admin_assign_question_to_stage(uuid,uuid,smallint) from public,anon;
grant execute on function uqi.uqi_admin_assign_question_to_stage(uuid,uuid,smallint) to authenticated;
