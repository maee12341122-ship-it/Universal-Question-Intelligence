create or replace function uqi.review_question(
  p_question_id uuid,
  p_reviewer_id uuid,
  p_decision uqi.review_decision,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public, pg_catalog
as $$
declare
  v_question uqi.questions%rowtype;
  v_category text;
  v_expertise text[];
  v_qualified boolean;
  v_publication jsonb;
begin
  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('pending_review','verified','needs_update') then
    raise exception 'question_not_in_reviewable_state';
  end if;

  select code into v_category from uqi.categories where id=v_question.category_id and active=true;
  if v_category is null then raise exception 'question_category_inactive'; end if;

  select expertise_categories, is_qualified
    into v_expertise, v_qualified
  from uqi.reviewer_profiles
  where user_id=p_reviewer_id;
  if not found or v_qualified is not true then
    raise exception 'reviewer_not_qualified';
  end if;

  if v_category='islamic' then
    if not (v_expertise && array['islamic','islamic_studies']) then
      raise exception 'islamic_reviewer_expertise_required';
    end if;
  elsif not (v_category = any(v_expertise) or 'all' = any(v_expertise)) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;

  insert into uqi.question_reviews(question_id,reviewer_id,decision,notes)
  values(p_question_id,p_reviewer_id,p_decision,left(p_notes,2000));

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(p_reviewer_id,'question_reviewed','question',p_question_id::text,
    jsonb_build_object('decision',p_decision,'category',v_category));

  if p_decision='approve' then
    v_publication := uqi.publish_question(p_question_id);
    return jsonb_build_object('review_recorded',true,'publication',v_publication);
  elsif p_decision='reject' then
    update uqi.questions set status='rejected', updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','rejected');
  else
    update uqi.questions set status='needs_update', updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','needs_update');
  end if;
end;
$$;

create or replace function uqi.get_admin_overview()
returns jsonb
language sql
stable
security definer
set search_path = uqi, public, pg_catalog
as $$
  select jsonb_build_object(
    'questions_total', (select count(*) from uqi.questions),
    'questions_draft', (select count(*) from uqi.questions where status='draft'),
    'questions_pending_review', (select count(*) from uqi.questions where status='pending_review'),
    'questions_verified', (select count(*) from uqi.questions where status='verified'),
    'questions_approved', (select count(*) from uqi.questions where status='approved'),
    'questions_rejected', (select count(*) from uqi.questions where status='rejected'),
    'questions_needs_update', (select count(*) from uqi.questions where status='needs_update'),
    'games_active', (select count(*) from uqi.game_integrations where active),
    'attempts_total', coalesce((select sum(attempts) from uqi.question_analytics),0),
    'correct_total', coalesce((select sum(correct_count) from uqi.question_analytics),0)
  );
$$;

revoke all on function uqi.review_question(uuid,uuid,uqi.review_decision,text) from public, anon, authenticated;
revoke all on function uqi.get_admin_overview() from public, anon, authenticated;
grant execute on function uqi.review_question(uuid,uuid,uqi.review_decision,text) to service_role;
grant execute on function uqi.get_admin_overview() to service_role;
