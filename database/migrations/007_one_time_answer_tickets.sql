create table if not exists uqi.question_delivery_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_hash text not null unique,
  question_id uuid not null references uqi.questions(id) on delete cascade,
  game_key text not null references uqi.game_integrations(game_key) on delete cascade,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists question_delivery_tickets_expiry_idx
  on uqi.question_delivery_tickets(expires_at);
create index if not exists question_delivery_tickets_game_idx
  on uqi.question_delivery_tickets(game_key, created_at desc);

alter table uqi.question_delivery_tickets enable row level security;
revoke all on table uqi.question_delivery_tickets from public, anon, authenticated;
grant all on table uqi.question_delivery_tickets to service_role;

create or replace function uqi.consume_question_ticket(
  p_ticket_hash text,
  p_game_key text
)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public, pg_catalog
as $$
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
$$;

revoke all on function uqi.consume_question_ticket(text,text) from public, anon, authenticated;
grant execute on function uqi.consume_question_ticket(text,text) to service_role;
