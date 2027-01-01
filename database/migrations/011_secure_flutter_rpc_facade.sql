-- Exposed public RPCs are invoker wrappers. Privileged function bodies live in private schema uqi.
alter function public.uqi_get_stage_bundle(text,integer,text) set schema uqi;
alter function public.uqi_submit_stage_answer(uuid,text,smallint,integer) set schema uqi;
alter function public.uqi_get_question_hint(uuid,smallint) set schema uqi;
alter function public.uqi_admin_overview() set schema uqi;
alter function public.uqi_review_question(uuid,uqi.review_decision,text) set schema uqi;

revoke all on function uqi.uqi_get_stage_bundle(text,integer,text) from public,anon;
revoke all on function uqi.uqi_submit_stage_answer(uuid,text,smallint,integer) from public,anon;
revoke all on function uqi.uqi_get_question_hint(uuid,smallint) from public,anon;
revoke all on function uqi.uqi_admin_overview() from public,anon;
revoke all on function uqi.uqi_review_question(uuid,uqi.review_decision,text) from public,anon;
grant execute on function uqi.uqi_get_stage_bundle(text,integer,text) to authenticated;
grant execute on function uqi.uqi_submit_stage_answer(uuid,text,smallint,integer) to authenticated;
grant execute on function uqi.uqi_get_question_hint(uuid,smallint) to authenticated;
grant execute on function uqi.uqi_admin_overview() to authenticated;
grant execute on function uqi.uqi_review_question(uuid,uqi.review_decision,text) to authenticated;

create or replace function public.uqi_get_stage_bundle(p_game_code text,p_stage_number integer,p_language text default 'ar')
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_get_stage_bundle(p_game_code,p_stage_number,p_language); $func$;
create or replace function public.uqi_submit_stage_answer(p_ticket_id uuid,p_answer text default null,p_option_order smallint default null,p_response_ms integer default null)
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_submit_stage_answer(p_ticket_id,p_answer,p_option_order,p_response_ms); $func$;
create or replace function public.uqi_get_question_hint(p_ticket_id uuid,p_hint_order smallint)
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_get_question_hint(p_ticket_id,p_hint_order); $func$;
create or replace function public.uqi_admin_overview()
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_admin_overview(); $func$;
create or replace function public.uqi_review_question(p_question_id uuid,p_decision uqi.review_decision,p_notes text default null)
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_review_question(p_question_id,p_decision,p_notes); $func$;

revoke all on function public.uqi_get_stage_bundle(text,integer,text) from public,anon;
revoke all on function public.uqi_submit_stage_answer(uuid,text,smallint,integer) from public,anon;
revoke all on function public.uqi_get_question_hint(uuid,smallint) from public,anon;
revoke all on function public.uqi_admin_overview() from public,anon;
revoke all on function public.uqi_review_question(uuid,uqi.review_decision,text) from public,anon;
grant execute on function public.uqi_get_stage_bundle(text,integer,text) to authenticated;
grant execute on function public.uqi_submit_stage_answer(uuid,text,smallint,integer) to authenticated;
grant execute on function public.uqi_get_question_hint(uuid,smallint) to authenticated;
grant execute on function public.uqi_admin_overview() to authenticated;
grant execute on function public.uqi_review_question(uuid,uqi.review_decision,text) to authenticated;
