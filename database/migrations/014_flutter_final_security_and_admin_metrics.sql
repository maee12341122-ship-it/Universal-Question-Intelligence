-- Recursively strip answer-bearing keys from player payloads, add real stage metrics
-- to the reviewer dashboard and provide invoker RPC with a text decision.

create or replace function uqi.strip_private_answer_fields(p_value jsonb)
returns jsonb
language plpgsql
immutable
set search_path=pg_catalog
as $func$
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
$func$;

create or replace function uqi.public_question_payload(p_payload jsonb)
returns jsonb
language sql
immutable
set search_path=pg_catalog,uqi
as $func$
  select uqi.strip_private_answer_fields(coalesce(p_payload,'{}'::jsonb));
$func$;

create or replace function uqi.uqi_admin_overview()
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public,uqi,auth
as $func$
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
$func$;

drop function if exists public.uqi_review_question(uuid,uqi.review_decision,text);
create or replace function public.uqi_review_question(
  p_question_id uuid,
  p_decision text,
  p_notes text default null
)
returns jsonb
language sql
security invoker
set search_path=pg_catalog,public,uqi
as $func$
  select uqi.uqi_review_question(
    p_question_id,
    p_decision::uqi.review_decision,
    p_notes
  );
$func$;
revoke all on function public.uqi_review_question(uuid,text,text) from public,anon;
grant execute on function public.uqi_review_question(uuid,text,text) to authenticated;

create or replace function uqi.uqi_get_stage_bundle(
  p_game_code text,p_stage_number integer,p_language text default 'ar'
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public,uqi,auth
as $func$
declare
  v_player uuid:=auth.uid();
  v_game uqi.game_catalog%rowtype;
  v_stage uqi.game_stages%rowtype;
  v_items jsonb:='[]'::jsonb;
  v_item record;
  v_ticket uuid;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  select * into v_game from uqi.game_catalog where game_code=p_game_code and active=true;
  if not found then raise exception 'game_not_found_or_inactive'; end if;
  if p_language not in ('ar','en') then raise exception 'unsupported_language'; end if;
  select * into v_stage from uqi.game_stages
    where game_code=p_game_code and stage_number=p_stage_number
      and stage_status='published' and language=p_language for update;
  if not found then raise exception 'stage_not_published'; end if;

  if exists(
    select 1 from uqi.game_stage_questions sq
    join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id and (
      q.status<>'approved'
      or (q.valid_until is not null and q.valid_until<=now())
      or (v_game.target_audience='children' and (
        q.target_audience not in ('children','family')
        or q.content_safety_status<>'approved' or q.is_sensitive
      ))
    )
  ) then
    update uqi.game_stages set stage_status='pending_review',published_at=null,updated_at=now()
      where id=v_stage.id;
    return jsonb_build_object(
      'error','stage_content_failed_live_safety_check',
      'status','pending_review',
      'questions','[]'::jsonb
    );
  end if;

  for v_item in
    select q.id,q.question_text,q.question_type,q.difficulty,q.language,
      uqi.public_question_payload(q.question_payload) as safe_payload,
      coalesce((select jsonb_agg(jsonb_build_object('order',o.option_order,'text',o.option_text) order by o.option_order)
        from uqi.question_options o where o.question_id=q.id),'[]'::jsonb) as options,
      (select count(*) from uqi.question_hints h where h.question_id=q.id) as hint_count
    from uqi.game_stage_questions sq
    join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id and q.status='approved'
    order by sq.slot_order
  loop
    select ticket_id into v_ticket
    from uqi.stage_attempt_tickets
    where game_code=p_game_code and stage_id=v_stage.id and question_id=v_item.id
      and player_id=v_player and expires_at>now() and consumed_at is null
    order by created_at desc limit 1;

    if v_ticket is null then
      if (select count(*) from uqi.stage_attempt_tickets
          where game_code=p_game_code and stage_id=v_stage.id and player_id=v_player
            and created_at>now()-interval '10 minutes')>=3 then
        raise exception 'stage_ticket_rate_limited';
      end if;
      insert into uqi.stage_attempt_tickets(game_code,stage_id,question_id,player_id,max_attempts)
      values(p_game_code,v_stage.id,v_item.id,v_player,
        case when v_item.question_type='multiple_choice' then 2 else 3 end)
      returning ticket_id into v_ticket;
    end if;

    v_items:=v_items||jsonb_build_array(jsonb_build_object(
      'questionId',v_item.id,'ticketId',v_ticket,'question',v_item.question_text,
      'type',v_item.question_type,'difficulty',v_item.difficulty,'language',v_item.language,
      'payload',v_item.safe_payload,'options',v_item.options,'hintCount',v_item.hint_count,
      'maxAttempts',case when v_item.question_type='multiple_choice' then 2 else 3 end
    ));
  end loop;

  if jsonb_array_length(v_items)<v_stage.required_questions then
    return jsonb_build_object('error','stage_has_insufficient_valid_questions','status','pending_review','questions','[]'::jsonb);
  end if;

  return jsonb_build_object('gameCode',p_game_code,'stageNumber',v_stage.stage_number,
    'worldNumber',ceil(v_stage.stage_number/100.0)::integer,'targetDifficulty',v_stage.target_difficulty,
    'status',v_stage.stage_status,'questions',v_items);
end;
$func$;
revoke all on function uqi.uqi_get_stage_bundle(text,integer,text) from public,anon;
grant execute on function uqi.uqi_get_stage_bundle(text,integer,text) to authenticated;

