create or replace function uqi.record_question_attempt(
  p_question_id uuid,
  p_game_key text,
  p_is_correct boolean,
  p_hint_used smallint default 0,
  p_response_ms integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public, pg_catalog
as $$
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
  select * into v_game from uqi.game_integrations where game_key=p_game_key and active=true;
  if not found then raise exception 'game integration is inactive or unknown'; end if;
  select * into v_question from uqi.questions where id=p_question_id and status='approved';
  if not found then raise exception 'question is not published'; end if;
  if not (select code = any(v_game.allowed_categories) from uqi.categories where id=v_question.category_id) then
    raise exception 'game is not allowed to use this category';
  end if;
  if not (v_question.language = any(v_game.allowed_languages)) then
    raise exception 'game is not allowed to use this language';
  end if;

  insert into uqi.question_analytics(
    question_id, game_key, attempts, correct_count,
    hint_1_count, hint_2_count, hint_3_count, avg_response_ms, measured_on
  ) values (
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
$$;
revoke all on function uqi.record_question_attempt(uuid,text,boolean,smallint,integer) from public, anon, authenticated;
grant execute on function uqi.record_question_attempt(uuid,text,boolean,smallint,integer) to service_role;
