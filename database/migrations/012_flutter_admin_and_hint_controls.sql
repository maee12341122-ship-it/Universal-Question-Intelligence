-- Reviewer RPCs and safe player feed; all hint policies are free until each game's wallet is wired.
update uqi.game_hint_policies set billing_mode='free',coin_cost=0 where game_code in ('world_alabqari','little_genius');

create or replace function uqi.public_question_payload(p_payload jsonb)
returns jsonb language sql immutable set search_path=pg_catalog
as $func$
select coalesce(p_payload,'{}'::jsonb)-'answer'-'correctAnswer'-'correct_answer'-'solution'-'answer_key'-'is_correct';
$func$;

create or replace function uqi.uqi_admin_review_queue()
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare v_uid uuid:=auth.uid(); v_expertise text[]; v_result jsonb;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  select expertise_categories into v_expertise from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true;
  if not found then raise exception 'reviewer_not_authorized'; end if;
  select coalesce(jsonb_agg(qj.item order by qj.created_at),'[]'::jsonb) into v_result
  from (
    select q.created_at,jsonb_build_object(
      'id',q.id,'category',c.code,'question',q.question_text,'correctAnswer',q.correct_answer,
      'type',q.question_type,'difficulty',q.difficulty,'language',q.language,'explanation',q.explanation,'status',q.status,
      'options',coalesce((select jsonb_agg(jsonb_build_object('order',o.option_order,'text',o.option_text,'isCorrect',o.is_correct) order by o.option_order) from uqi.question_options o where o.question_id=q.id),'[]'::jsonb),
      'hints',coalesce((select jsonb_agg(jsonb_build_object('order',h.hint_order,'text',h.hint_text) order by h.hint_order) from uqi.question_hints h where h.question_id=q.id),'[]'::jsonb),
      'sources',coalesce((select jsonb_agg(jsonb_build_object('title',s.source_title,'url',s.source_url,'publisher',s.publisher,'type',s.source_type,'excerpt',s.evidence_excerpt,'reliability',s.reliability_score) from uqi.question_sources s where s.question_id=q.id),'[]'::jsonb),
      'verification',coalesce((select jsonb_agg(jsonb_build_object('verdict',v.verdict,'confidence',v.confidence,'findings',v.findings,'checkedAt',v.checked_at) order by v.checked_at desc) from uqi.verification_runs v where v.question_id=q.id),'[]'::jsonb),
      'targetAudience',q.target_audience,'contentSafety',q.content_safety_status
    ) as item
    from uqi.questions q join uqi.categories c on c.id=q.category_id
    where q.status in ('pending_review','verified','needs_update')
      and ('all'=any(v_expertise) or c.code=any(v_expertise) or (c.code='islamic' and 'islamic_studies'=any(v_expertise)))
    order by q.created_at limit 100
  ) qj;
  return v_result;
end;
$func$;

create or replace function uqi.uqi_admin_stage_plan()
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare v_uid uuid:=auth.uid(); v_result jsonb;
begin
  if v_uid is null or not exists(select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true) then
    raise exception 'reviewer_not_authorized';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'gameCode',g.game_code,'nameAr',g.display_name_ar,'targetStages',g.target_stage_count,'legacyStages',g.legacy_stage_count,
    'worlds',(select jsonb_agg(jsonb_build_object(
      'worldNumber',w.world_number,'title',w.title_ar,'tier',w.difficulty_tier,
      'totalStages',(select count(*) from uqi.game_stages s where s.world_id=w.id),
      'preserved',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='legacy_preserved'),
      'planned',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='planned'),
      'published',(select count(*) from uqi.game_stages s where s.world_id=w.id and s.stage_status='published')
    ) order by w.world_number) from uqi.game_worlds w where w.game_code=g.game_code)
  ) order by g.game_code),'[]'::jsonb) into v_result
  from uqi.game_catalog g where g.active=true;
  return v_result;
end;
$func$;

create or replace function uqi.uqi_publish_stage_for_reviewer(p_stage_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,uqi,auth
as $func$
declare v_uid uuid:=auth.uid();
begin
  if v_uid is null or not exists(select 1 from uqi.reviewer_profiles where user_id=v_uid and is_qualified=true) then
    raise exception 'reviewer_not_authorized';
  end if;
  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id)
  values(v_uid,'stage_publish_requested','game_stage',p_stage_id::text);
  return uqi.publish_game_stage(p_stage_id);
end;
$func$;

revoke all on function uqi.uqi_admin_review_queue() from public,anon;
revoke all on function uqi.uqi_admin_stage_plan() from public,anon;
revoke all on function uqi.uqi_publish_stage_for_reviewer(uuid) from public,anon;
grant execute on function uqi.uqi_admin_review_queue() to authenticated;
grant execute on function uqi.uqi_admin_stage_plan() to authenticated;
grant execute on function uqi.uqi_publish_stage_for_reviewer(uuid) to authenticated;

create or replace function public.uqi_admin_review_queue()
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_admin_review_queue(); $func$;
create or replace function public.uqi_admin_stage_plan()
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_admin_stage_plan(); $func$;
create or replace function public.uqi_publish_stage(p_stage_id uuid)
returns jsonb language sql security invoker set search_path=pg_catalog,public,uqi
as $func$ select uqi.uqi_publish_stage_for_reviewer(p_stage_id); $func$;

revoke all on function public.uqi_admin_review_queue() from public,anon;
revoke all on function public.uqi_admin_stage_plan() from public,anon;
revoke all on function public.uqi_publish_stage(uuid) from public,anon;
grant execute on function public.uqi_admin_review_queue() to authenticated;
grant execute on function public.uqi_admin_stage_plan() to authenticated;
grant execute on function public.uqi_publish_stage(uuid) to authenticated;
