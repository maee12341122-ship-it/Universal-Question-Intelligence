-- Flutter + Supabase only: two game catalogs and 5,000-stage plans.
alter table uqi.questions
  add column if not exists question_payload jsonb not null default '{}'::jsonb,
  add column if not exists target_audience text not null default 'general'
    check (target_audience in ('general','children','family')),
  add column if not exists age_min smallint,
  add column if not exists age_max smallint,
  add column if not exists content_safety_status text not null default 'unreviewed'
    check (content_safety_status in ('unreviewed','approved','blocked')),
  add column if not exists content_theme text,
  add column if not exists curriculum_tag text,
  add column if not exists is_sensitive boolean not null default false,
  add column if not exists is_time_sensitive boolean not null default false;

alter table uqi.question_hints
  add column if not exists hint_payload jsonb not null default '{}'::jsonb;

create table if not exists uqi.game_catalog (
  game_code text primary key check (game_code in ('world_alabqari','little_genius')),
  display_name_ar text not null,
  display_name_en text not null,
  target_stage_count integer not null default 5000 check (target_stage_count between 1 and 10000),
  legacy_stage_count integer not null default 1000 check (legacy_stage_count >= 0),
  target_audience text not null check (target_audience in ('general','children','family')),
  default_language text not null default 'ar' check (default_language in ('ar','en')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists uqi.game_worlds (
  id uuid primary key default gen_random_uuid(),
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  world_number smallint not null check (world_number between 1 and 100),
  title_ar text not null,
  title_en text not null,
  theme_code text not null,
  difficulty_tier smallint not null check (difficulty_tier between 1 and 5),
  created_at timestamptz not null default now(),
  unique(game_code,world_number)
);

create table if not exists uqi.game_stages (
  id uuid primary key default gen_random_uuid(),
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  world_id uuid not null references uqi.game_worlds(id) on delete cascade,
  stage_number integer not null check (stage_number between 1 and 10000),
  stage_in_world smallint not null check (stage_in_world between 1 and 100),
  target_difficulty smallint references uqi.difficulty_rubrics(difficulty),
  difficulty_tier smallint not null check (difficulty_tier between 1 and 5),
  stage_status text not null default 'planned'
    check (stage_status in ('legacy_preserved','planned','draft','pending_review','published','disabled')),
  required_questions smallint not null default 1 check (required_questions between 1 and 10),
  language text not null default 'ar' check (language in ('ar','en')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(game_code,stage_number),
  unique(world_id,stage_in_world)
);

create table if not exists uqi.game_stage_questions (
  id uuid primary key default gen_random_uuid(),
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  stage_id uuid not null references uqi.game_stages(id) on delete cascade,
  question_id uuid not null references uqi.questions(id) on delete restrict,
  slot_order smallint not null check (slot_order between 1 and 10),
  interaction_mode text not null default 'multiple_choice'
    check (interaction_mode in ('multiple_choice','true_false','short_answer','logic_puzzle','sequence','matching','word_order','fill_blank','image_riddle')),
  created_at timestamptz not null default now(),
  unique(stage_id,slot_order),
  unique(game_code,question_id)
);

create table if not exists uqi.game_hint_policies (
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  difficulty smallint not null references uqi.difficulty_rubrics(difficulty),
  hint_order smallint not null check (hint_order between 1 and 3),
  hint_kind text not null check (hint_kind in ('direction','narrowing','strong_clue')),
  billing_mode text not null check (billing_mode in ('free','game_coins','rewarded_ad')),
  coin_cost integer not null default 0 check (coin_cost >= 0),
  enabled boolean not null default true,
  primary key(game_code,difficulty,hint_order)
);

create table if not exists uqi.stage_attempt_tickets (
  ticket_id uuid primary key default gen_random_uuid(),
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  stage_id uuid not null references uqi.game_stages(id) on delete cascade,
  question_id uuid not null references uqi.questions(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null default (now() + interval '20 minutes'),
  attempts_used smallint not null default 0 check (attempts_used between 0 and 3),
  max_attempts smallint not null default 3 check (max_attempts between 1 and 3),
  highest_hint_order smallint not null default 0 check (highest_hint_order between 0 and 3),
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists uqi.stage_attempt_results (
  id bigint generated always as identity primary key,
  ticket_id uuid not null references uqi.stage_attempt_tickets(ticket_id) on delete cascade,
  game_code text not null references uqi.game_catalog(game_code) on delete cascade,
  stage_id uuid not null references uqi.game_stages(id) on delete cascade,
  question_id uuid not null references uqi.questions(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  is_correct boolean not null,
  attempt_number smallint not null check (attempt_number between 1 and 3),
  hint_order_used smallint not null default 0 check (hint_order_used between 0 and 3),
  response_ms integer check (response_ms is null or response_ms between 0 and 3600000),
  created_at timestamptz not null default now()
);

create table if not exists uqi.stage_hint_events (
  id bigint generated always as identity primary key,
  ticket_id uuid not null references uqi.stage_attempt_tickets(ticket_id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  hint_order smallint not null check (hint_order between 1 and 3),
  billing_mode text not null check (billing_mode in ('free','game_coins','rewarded_ad')),
  coin_cost integer not null default 0,
  created_at timestamptz not null default now(),
  unique(ticket_id,hint_order)
);

create index if not exists game_stages_status_idx on uqi.game_stages(game_code,stage_status,stage_number);
create index if not exists game_stage_questions_stage_idx on uqi.game_stage_questions(stage_id,slot_order);
create index if not exists stage_attempt_tickets_player_idx on uqi.stage_attempt_tickets(player_id,game_code,created_at desc);
create index if not exists stage_attempt_tickets_expiry_idx on uqi.stage_attempt_tickets(expires_at);
create index if not exists stage_attempt_results_player_idx on uqi.stage_attempt_results(player_id,game_code,created_at desc);
create index if not exists stage_hint_events_player_idx on uqi.stage_hint_events(player_id,created_at desc);

insert into uqi.game_catalog(game_code,display_name_ar,display_name_en,target_stage_count,legacy_stage_count,target_audience,default_language)
values
 ('world_alabqari','عالم العبقري','World of Genius',5000,1000,'general','ar'),
 ('little_genius','العبقري الصغير','Little Genius',5000,1000,'children','ar')
on conflict(game_code) do update set
 display_name_ar=excluded.display_name_ar,
 display_name_en=excluded.display_name_en,
 target_stage_count=excluded.target_stage_count,
 legacy_stage_count=excluded.legacy_stage_count,
 target_audience=excluded.target_audience,
 default_language=excluded.default_language;

insert into uqi.game_worlds(game_code,world_number,title_ar,title_en,theme_code,difficulty_tier)
select g.game_code,n::smallint,
       'العالم '||lpad(n::text,2,'0'),
       'World '||lpad(n::text,2,'0'),
       'world_'||lpad(n::text,2,'0'),
       ceil(n/10.0)::smallint
from uqi.game_catalog g cross join generate_series(1,50) n
on conflict(game_code,world_number) do nothing;

insert into uqi.game_stages(game_code,world_id,stage_number,stage_in_world,target_difficulty,difficulty_tier,stage_status,required_questions,language)
select
  g.game_code,w.id,s.stage_number,(((s.stage_number-1)%100)+1)::smallint,
  case when s.stage_number <= 1000 then null else
    case w.difficulty_tier
      when 1 then case when (((s.stage_number-1)%100)+1)<=20 then 1 when (((s.stage_number-1)%100)+1)<=70 then 2 when (((s.stage_number-1)%100)+1)<=95 then 3 else 4 end
      when 2 then case when (((s.stage_number-1)%100)+1)<=10 then 1 when (((s.stage_number-1)%100)+1)<=45 then 2 when (((s.stage_number-1)%100)+1)<=80 then 3 when (((s.stage_number-1)%100)+1)<=95 then 4 else 5 end
      when 3 then case when (((s.stage_number-1)%100)+1)<=5 then 1 when (((s.stage_number-1)%100)+1)<=25 then 2 when (((s.stage_number-1)%100)+1)<=60 then 3 when (((s.stage_number-1)%100)+1)<=90 then 4 else 5 end
      when 4 then case when (((s.stage_number-1)%100)+1)<=10 then 2 when (((s.stage_number-1)%100)+1)<=35 then 3 when (((s.stage_number-1)%100)+1)<=75 then 4 else 5 end
      else case when (((s.stage_number-1)%100)+1)<=5 then 2 when (((s.stage_number-1)%100)+1)<=20 then 3 when (((s.stage_number-1)%100)+1)<=55 then 4 else 5 end
    end
  end,
  w.difficulty_tier,
  case when s.stage_number<=1000 then 'legacy_preserved' else 'planned' end,
  1,g.default_language
from uqi.game_catalog g
join uqi.game_worlds w on w.game_code=g.game_code
cross join generate_series(1,5000) as s(stage_number)
where w.world_number=ceil(s.stage_number/100.0)::integer
on conflict(game_code,stage_number) do nothing;

insert into uqi.game_hint_policies(game_code,difficulty,hint_order,hint_kind,billing_mode,coin_cost)
select g.game_code,d.difficulty,h.hint_order,
  case h.hint_order when 1 then 'direction' when 2 then 'narrowing' else 'strong_clue' end,
  case h.hint_order when 1 then 'free' else 'game_coins' end,
  case h.hint_order when 1 then 0 when 2 then d.difficulty*5 else d.difficulty*10 end
from uqi.game_catalog g cross join uqi.difficulty_rubrics d
cross join generate_series(1,3) h(hint_order)
on conflict(game_code,difficulty,hint_order) do nothing;

create or replace function uqi.validate_stage_question_placement()
returns trigger language plpgsql set search_path=pg_catalog,uqi,public
as $func$
declare
  v_question uqi.questions%rowtype;
  v_game uqi.game_catalog%rowtype;
  v_stage uqi.game_stages%rowtype;
begin
  select * into v_stage from uqi.game_stages where id=new.stage_id;
  select * into v_game from uqi.game_catalog where game_code=new.game_code;
  select * into v_question from uqi.questions where id=new.question_id;
  if not found or v_question.status <> 'approved' then
    raise exception 'Only approved questions can be assigned to a stage';
  end if;
  if v_stage.game_code <> new.game_code then raise exception 'Stage and content game codes must match'; end if;
  if v_question.language <> v_stage.language then raise exception 'Question language does not match the stage language'; end if;
  if v_question.valid_until is not null and v_question.valid_until < now() then raise exception 'Expired questions cannot be assigned to a stage'; end if;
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
  if v_stage.target_difficulty is not null and abs(v_question.difficulty-v_stage.target_difficulty)>1 then
    raise exception 'Question difficulty is outside the stage tolerance';
  end if;
  return new;
end;
$func$;

drop trigger if exists game_stage_question_guard on uqi.game_stage_questions;
create trigger game_stage_question_guard before insert or update on uqi.game_stage_questions
for each row execute function uqi.validate_stage_question_placement();

create or replace function uqi.publish_game_stage(p_stage_id uuid)
returns jsonb language plpgsql security definer set search_path=uqi,public,pg_catalog
as $func$
declare
  v_stage uqi.game_stages%rowtype;
  v_count integer;
  v_distinct integer;
  v_bad integer;
begin
  select * into v_stage from uqi.game_stages where id=p_stage_id for update;
  if not found then return jsonb_build_object('published',false,'errors',jsonb_build_array('stage_not_found')); end if;
  select count(*),count(distinct question_id),
    count(*) filter (where q.status<>'approved' or (q.valid_until is not null and q.valid_until<now()))
  into v_count,v_distinct,v_bad
  from uqi.game_stage_questions sq join uqi.questions q on q.id=sq.question_id
  where sq.stage_id=p_stage_id;
  if v_count<v_stage.required_questions then return jsonb_build_object('published',false,'errors',jsonb_build_array('not_enough_questions')); end if;
  if v_count<>v_distinct then return jsonb_build_object('published',false,'errors',jsonb_build_array('duplicate_questions_in_stage')); end if;
  if v_bad>0 then return jsonb_build_object('published',false,'errors',jsonb_build_array('unapproved_or_expired_questions')); end if;
  update uqi.game_stages set stage_status='published',published_at=now(),updated_at=now()
    where id=p_stage_id and stage_status in ('planned','draft','pending_review');
  return jsonb_build_object('published',true,'stage_id',p_stage_id,'question_count',v_count);
end;
$func$;

create or replace function public.uqi_get_stage_bundle(p_game_code text,p_stage_number integer,p_language text default 'ar')
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare
  v_player uuid := auth.uid();
  v_game uqi.game_catalog%rowtype;
  v_stage uqi.game_stages%rowtype;
  v_items jsonb := '[]'::jsonb;
  v_item record;
  v_ticket uuid;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  select * into v_game from uqi.game_catalog where game_code=p_game_code and active=true;
  if not found then raise exception 'game_not_found_or_inactive'; end if;
  if p_language not in ('ar','en') then raise exception 'unsupported_language'; end if;
  select * into v_stage from uqi.game_stages where game_code=p_game_code and stage_number=p_stage_number and stage_status='published' and language=p_language;
  if not found then raise exception 'stage_not_published'; end if;
  for v_item in
    select q.id,q.question_text,q.question_type,q.difficulty,q.language,q.question_payload,
      coalesce((select jsonb_agg(jsonb_build_object('order',o.option_order,'text',o.option_text) order by o.option_order) from uqi.question_options o where o.question_id=q.id),'[]'::jsonb) as options,
      (select count(*) from uqi.question_hints h where h.question_id=q.id) as hint_count
    from uqi.game_stage_questions sq join uqi.questions q on q.id=sq.question_id
    where sq.stage_id=v_stage.id order by sq.slot_order
  loop
    insert into uqi.stage_attempt_tickets(game_code,stage_id,question_id,player_id)
    values(p_game_code,v_stage.id,v_item.id,v_player) returning ticket_id into v_ticket;
    v_items:=v_items||jsonb_build_array(jsonb_build_object(
      'questionId',v_item.id,'ticketId',v_ticket,'question',v_item.question_text,
      'type',v_item.question_type,'difficulty',v_item.difficulty,'language',v_item.language,
      'payload',v_item.question_payload,'options',v_item.options,'hintCount',v_item.hint_count,'maxAttempts',3
    ));
  end loop;
  return jsonb_build_object('gameCode',p_game_code,'stageNumber',v_stage.stage_number,
    'worldNumber',ceil(v_stage.stage_number/100.0)::integer,'targetDifficulty',v_stage.target_difficulty,
    'status',v_stage.stage_status,'questions',v_items);
end;
$func$;

create or replace function public.uqi_submit_stage_answer(p_ticket_id uuid,p_answer text default null,p_option_order smallint default null,p_response_ms integer default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare
  v_player uuid:=auth.uid();
  v_ticket uqi.stage_attempt_tickets%rowtype;
  v_question uqi.questions%rowtype;
  v_correct boolean:=false;
  v_attempt smallint;
  v_remaining smallint;
  v_answer text;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if p_response_ms is not null and (p_response_ms<0 or p_response_ms>3600000) then raise exception 'invalid_response_time'; end if;
  select * into v_ticket from uqi.stage_attempt_tickets where ticket_id=p_ticket_id and player_id=v_player for update;
  if not found or v_ticket.expires_at<=now() or v_ticket.consumed_at is not null then raise exception 'ticket_expired_or_consumed'; end if;
  if v_ticket.attempts_used>=v_ticket.max_attempts then raise exception 'attempt_limit_reached'; end if;
  select * into v_question from uqi.questions where id=v_ticket.question_id and status='approved';
  if not found then raise exception 'question_unavailable'; end if;
  if v_question.question_type='multiple_choice' then
    if p_option_order is null or p_option_order not between 1 and 4 then raise exception 'valid_option_order_required'; end if;
    select is_correct into v_correct from uqi.question_options where question_id=v_question.id and option_order=p_option_order;
    if v_correct is null then raise exception 'option_not_found'; end if;
  else
    if p_answer is null or length(trim(p_answer))=0 then raise exception 'answer_required'; end if;
    v_answer:=uqi.normalize_question_text(p_answer);
    v_correct:=v_answer=uqi.normalize_question_text(v_question.correct_answer)
      or exists(select 1 from uqi.question_answer_variants av where av.question_id=v_question.id and v_answer=uqi.normalize_question_text(av.answer_text));
  end if;
  v_attempt:=v_ticket.attempts_used+1;
  v_remaining:=v_ticket.max_attempts-v_attempt;
  insert into uqi.stage_attempt_results(ticket_id,game_code,stage_id,question_id,player_id,is_correct,attempt_number,hint_order_used,response_ms)
  values(v_ticket.ticket_id,v_ticket.game_code,v_ticket.stage_id,v_ticket.question_id,v_player,coalesce(v_correct,false),v_attempt,v_ticket.highest_hint_order,p_response_ms);
  update uqi.stage_attempt_tickets set attempts_used=v_attempt,consumed_at=case when v_correct or v_remaining=0 then now() else null end where ticket_id=v_ticket.ticket_id;
  return jsonb_build_object('correct',coalesce(v_correct,false),'attemptsUsed',v_attempt,
    'attemptsRemaining',greatest(v_remaining,0),'completed',coalesce(v_correct,false),
    'explanation',case when v_correct then v_question.explanation else null end);
end;
$func$;

create or replace function public.uqi_get_question_hint(p_ticket_id uuid,p_hint_order smallint)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare
  v_player uuid:=auth.uid();
  v_ticket uqi.stage_attempt_tickets%rowtype;
  v_question uqi.questions%rowtype;
  v_policy uqi.game_hint_policies%rowtype;
  v_hint uqi.question_hints%rowtype;
begin
  if v_player is null then raise exception 'authentication_required'; end if;
  if p_hint_order not between 1 and 3 then raise exception 'invalid_hint_order'; end if;
  select * into v_ticket from uqi.stage_attempt_tickets where ticket_id=p_ticket_id and player_id=v_player and expires_at>now() and consumed_at is null for update;
  if not found then raise exception 'ticket_expired_or_consumed'; end if;
  if p_hint_order>v_ticket.highest_hint_order+1 then raise exception 'hints_must_be_requested_in_order'; end if;
  select * into v_question from uqi.questions where id=v_ticket.question_id;
  select * into v_policy from uqi.game_hint_policies where game_code=v_ticket.game_code and difficulty=v_question.difficulty and hint_order=p_hint_order and enabled=true;
  if not found then raise exception 'hint_policy_not_available'; end if;
  select * into v_hint from uqi.question_hints where question_id=v_question.id and hint_order=p_hint_order;
  if not found then raise exception 'hint_not_available'; end if;
  update uqi.stage_attempt_tickets set highest_hint_order=greatest(highest_hint_order,p_hint_order) where ticket_id=p_ticket_id;
  insert into uqi.stage_hint_events(ticket_id,player_id,hint_order,billing_mode,coin_cost)
  values(p_ticket_id,v_player,p_hint_order,v_policy.billing_mode,v_policy.coin_cost) on conflict(ticket_id,hint_order) do nothing;
  return jsonb_build_object('hintOrder',p_hint_order,'hintText',v_hint.hint_text,'hintPayload',v_hint.hint_payload,
    'billingMode',v_policy.billing_mode,'coinCost',v_policy.coin_cost);
end;
$func$;

revoke all on function public.uqi_get_stage_bundle(text,integer,text) from public,anon;
revoke all on function public.uqi_submit_stage_answer(uuid,text,smallint,integer) from public,anon;
revoke all on function public.uqi_get_question_hint(uuid,smallint) from public,anon;
grant execute on function public.uqi_get_stage_bundle(text,integer,text) to authenticated;
grant execute on function public.uqi_submit_stage_answer(uuid,text,smallint,integer) to authenticated;
grant execute on function public.uqi_get_question_hint(uuid,smallint) to authenticated;

do $func$
declare t record;
begin
  for t in select tablename from pg_tables where schemaname='uqi'
    and tablename in ('game_catalog','game_worlds','game_stages','game_stage_questions','game_hint_policies','stage_attempt_tickets','stage_attempt_results','stage_hint_events')
  loop
    execute format('alter table uqi.%I enable row level security',t.tablename);
    execute format('revoke all on table uqi.%I from public,anon,authenticated',t.tablename);
    execute format('grant all on table uqi.%I to service_role',t.tablename);
  end loop;
end;
$func$;
