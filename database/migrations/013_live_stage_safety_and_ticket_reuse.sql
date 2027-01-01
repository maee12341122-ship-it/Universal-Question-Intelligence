-- Invalidate every dependent published stage when approved content or child-safety data changes.
create or replace function uqi.invalidate_approved_question_content()
returns trigger language plpgsql set search_path=pg_catalog,uqi,public
as $func$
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
    new.status:='needs_update';
    new.approved_at:=null;
    new.verified_at:=null;
    new.updated_at:=now();
  end if;
  return new;
end;
$func$;

create or replace function uqi.unpublish_stages_when_question_invalidated()
returns trigger language plpgsql set search_path=pg_catalog,uqi,public
as $func$
begin
  if old.status='approved' and new.status is distinct from 'approved' then
    update uqi.game_stages s set stage_status='pending_review',published_at=null,updated_at=now()
    where s.stage_status='published' and exists(
      select 1 from uqi.game_stage_questions sq where sq.stage_id=s.id and sq.question_id=new.id
    );
  end if;
  return new;
end;
$func$;
drop trigger if exists question_unapproval_unpublishes_stages on uqi.questions;
create trigger question_unapproval_unpublishes_stages
after update of status on uqi.questions for each row
execute function uqi.unpublish_stages_when_question_invalidated();

create or replace function uqi.uqi_get_stage_bundle(
  p_game_code text,p_stage_number integer,p_language text default 'ar'
)
returns jsonb language plpgsql security definer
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
    select 1 from uqi.game_stage_questions sq join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id and (
      q.status<>'approved' or (q.valid_until is not null and q.valid_until<=now())
      or (v_game.target_audience='children' and (
        q.target_audience not in ('children','family') or q.content_safety_status<>'approved' or q.is_sensitive
      ))
    )
  ) then
    update uqi.game_stages set stage_status='pending_review',published_at=null,updated_at=now()
      where id=v_stage.id;
    raise exception 'stage_content_failed_live_safety_check';
  end if;

  for v_item in
    select q.id,q.question_text,q.question_type,q.difficulty,q.language,
      uqi.public_question_payload(q.question_payload) as safe_payload,
      coalesce((select jsonb_agg(jsonb_build_object('order',o.option_order,'text',o.option_text) order by o.option_order)
        from uqi.question_options o where o.question_id=q.id),'[]'::jsonb) as options,
      (select count(*) from uqi.question_hints h where h.question_id=q.id) as hint_count
    from uqi.game_stage_questions sq join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id and q.status='approved' order by sq.slot_order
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
  if jsonb_array_length(v_items)<v_stage.required_questions then raise exception 'stage_has_insufficient_valid_questions'; end if;
  return jsonb_build_object('gameCode',p_game_code,'stageNumber',v_stage.stage_number,
    'worldNumber',ceil(v_stage.stage_number/100.0)::integer,'targetDifficulty',v_stage.target_difficulty,
    'status',v_stage.stage_status,'questions',v_items);
end;
$func$;

revoke all on function uqi.uqi_get_stage_bundle(text,integer,text) from public,anon;
grant execute on function uqi.uqi_get_stage_bundle(text,integer,text) to authenticated;
