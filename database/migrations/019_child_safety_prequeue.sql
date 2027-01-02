-- 019: expose draft child/family content to qualified safety reviewers before queueing.
-- This closes the safety-review deadlock: child content must pass safety before
-- uqi_admin_queue_question will move it to the domain-review queue.

create or replace function uqi.uqi_admin_child_safety_queue()
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, uqi, auth
as $function$
declare
  v_uid uuid := auth.uid();
  v_expertise text[];
  v_result jsonb;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;

  select expertise_categories into v_expertise
  from uqi.reviewer_profiles
  where user_id=v_uid and is_qualified=true;
  if not found or not ('all'=any(v_expertise) or 'child_safety'=any(v_expertise)) then
    raise exception 'child_safety_reviewer_required';
  end if;

  select coalesce(jsonb_agg(item order by created_at),'[]'::jsonb)
    into v_result
  from (
    select q.created_at,jsonb_build_object(
      'id',q.id,
      'category',c.code,
      'question',q.question_text,
      'correctAnswer',q.correct_answer,
      'explanation',q.explanation,
      'difficulty',q.difficulty,
      'targetAudience',q.target_audience,
      'ageMin',q.age_min,
      'ageMax',q.age_max,
      'contentSafety',q.content_safety_status,
      'status',q.status,
      'options',coalesce((
        select jsonb_agg(jsonb_build_object(
          'order',o.option_order,'text',o.option_text,'isCorrect',o.is_correct
        ) order by o.option_order)
        from uqi.question_options o where o.question_id=q.id
      ),'[]'::jsonb),
      'hints',coalesce((
        select jsonb_agg(jsonb_build_object(
          'order',h.hint_order,'text',h.hint_text
        ) order by h.hint_order)
        from uqi.question_hints h where h.question_id=q.id
      ),'[]'::jsonb),
      'sources',coalesce((
        select jsonb_agg(jsonb_build_object(
          'title',s.source_title,'url',s.source_url,'publisher',s.publisher,
          'excerpt',s.evidence_excerpt,'type',s.source_type
        ))
        from uqi.question_sources s where s.question_id=q.id
      ),'[]'::jsonb)
    ) as item
    from uqi.questions q
    join uqi.categories c on c.id=q.category_id
    where q.target_audience in ('children','family')
      and q.content_safety_status<>'approved'
      and q.status in ('draft','needs_update','pending_review')
      and not exists(
        select 1 from uqi.audit_logs a
        where a.action='question_draft_created'
          and a.entity_type='question'
          and a.entity_id=q.id::text
          and a.actor_id=v_uid
      )
    order by q.created_at
    limit 100
  ) safety_items;

  return v_result;
end;
$function$;

create or replace function public.uqi_admin_child_safety_queue()
returns jsonb
language sql
security invoker
set search_path=pg_catalog,public,uqi
as $function$
  select uqi.uqi_admin_child_safety_queue();
$function$;

revoke all on function uqi.uqi_admin_child_safety_queue() from public,anon;
revoke all on function public.uqi_admin_child_safety_queue() from public,anon;
grant execute on function uqi.uqi_admin_child_safety_queue() to authenticated;
grant execute on function public.uqi_admin_child_safety_queue() to authenticated;
