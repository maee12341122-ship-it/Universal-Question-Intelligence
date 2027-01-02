-- 017: independent child-safety, verification and approval gates.
-- Additive migration. Apply only after review and backup; never rewrite prior migrations.

create table if not exists uqi.question_safety_reviews (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references uqi.questions(id) on delete cascade,
  reviewer_id uuid not null references auth.users(id),
  decision text not null check (decision in ('approve','block')),
  notes text not null check (length(trim(notes)) >= 20),
  created_at timestamptz not null default now()
);

create index if not exists question_safety_reviews_question_idx
  on uqi.question_safety_reviews(question_id, created_at desc);

alter table uqi.question_safety_reviews enable row level security;
revoke all on table uqi.question_safety_reviews from public, anon, authenticated;
grant all on table uqi.question_safety_reviews to service_role;
grant usage on schema uqi to authenticated;

create or replace function uqi.uqi_admin_review_child_safety(
  p_question_id uuid,
  p_decision text,
  p_notes text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_question uqi.questions%rowtype;
  v_expertise text[];
  v_id uuid;
  v_status text;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if p_decision not in ('approve','block') then raise exception 'invalid_safety_decision'; end if;
  if length(trim(coalesce(p_notes,''))) < 20 then raise exception 'safety_review_notes_required'; end if;

  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.target_audience not in ('children','family') then raise exception 'child_safety_review_not_applicable'; end if;

  select expertise_categories into v_expertise
  from uqi.reviewer_profiles
  where user_id=v_uid and is_qualified=true;
  if not found or not ('all'=any(v_expertise) or 'child_safety'=any(v_expertise)) then
    raise exception 'child_safety_reviewer_required';
  end if;

  if exists (
    select 1 from uqi.audit_logs
    where action='question_draft_created' and entity_type='question'
      and entity_id=p_question_id::text and actor_id=v_uid
  ) then raise exception 'author_cannot_review_own_child_safety'; end if;

  insert into uqi.question_safety_reviews(question_id,reviewer_id,decision,notes)
  values(p_question_id,v_uid,p_decision,left(trim(p_notes),2000))
  returning id into v_id;

  v_status := case when p_decision='approve' then 'approved' else 'blocked' end;
  update uqi.questions
  set content_safety_status=v_status,
      status=case when p_decision='block' and status in ('approved','verified','pending_review') then 'needs_update' else status end,
      approved_at=case when p_decision='block' then null else approved_at end,
      verified_at=case when p_decision='block' then null else verified_at end,
      updated_at=now()
  where id=p_question_id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(v_uid,'child_safety_review_recorded','question',p_question_id::text,
    jsonb_build_object('decision',p_decision,'reviewId',v_id));

  return jsonb_build_object('recorded',true,'reviewId',v_id,'contentSafetyStatus',v_status);
end;
$function$;

create or replace function uqi.uqi_admin_record_verification(
  p_question_id uuid,
  p_verdict text,
  p_confidence numeric,
  p_findings jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_expertise text[];
  v_category text;
  v_question uqi.questions%rowtype;
  v_id uuid;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if p_verdict not in ('pass','fail','uncertain') then raise exception 'invalid_verdict'; end if;
  if p_confidence is null or p_confidence<0 or p_confidence>1 then raise exception 'invalid_confidence'; end if;
  if p_verdict='pass' and p_confidence<0.90 then raise exception 'passing_verification_requires_90_percent_confidence'; end if;
  if jsonb_typeof(coalesce(p_findings,'{}'::jsonb))<>'object' then raise exception 'verification_findings_must_be_object'; end if;

  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('pending_review','verified','needs_update') then
    raise exception 'question_not_in_verification_queue';
  end if;

  if exists (
    select 1 from uqi.audit_logs
    where action='question_draft_created' and entity_type='question'
      and entity_id=p_question_id::text and actor_id=v_uid
  ) then raise exception 'author_cannot_verify_own_question'; end if;

  if length(trim(coalesce(p_findings->>'reviewNotes',''))) < 20 then
    raise exception 'verification_notes_required';
  end if;
  if p_verdict='pass' then
    if coalesce((p_findings->>'answerChecked')::boolean,false) is not true
      or coalesce((p_findings->>'sourceChecked')::boolean,false) is not true
      or coalesce((p_findings->>'hintsChecked')::boolean,false) is not true
      or coalesce((p_findings->>'difficultyChecked')::boolean,false) is not true
      or length(trim(coalesce(p_findings->>'reviewNotes',''))) < 20 then
      raise exception 'verification_checklist_and_notes_required';
    end if;
  end if;

  select c.code into v_category
  from uqi.categories c where c.id=v_question.category_id;
  select coalesce(display_name,'Qualified reviewer'),expertise_categories
    into v_name,v_expertise
  from uqi.reviewer_profiles
  where user_id=v_uid and is_qualified=true;
  if not found then raise exception 'reviewer_not_authorized'; end if;
  if not ('all'=any(v_expertise) or v_category=any(v_expertise)
      or (v_category='islamic' and 'islamic_studies'=any(v_expertise))) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;

  if v_question.target_audience in ('children','family') and p_verdict='pass' then
    if v_question.content_safety_status<>'approved' or not exists (
      select 1 from uqi.question_safety_reviews s
      join uqi.reviewer_profiles rp on rp.user_id=s.reviewer_id
        and rp.is_qualified=true
        and ('all'=any(rp.expertise_categories) or 'child_safety'=any(rp.expertise_categories))
      where s.question_id=p_question_id and s.decision='approve'
        and s.reviewer_id<>v_uid
    ) then raise exception 'independent_child_safety_approval_required'; end if;
  end if;

  insert into uqi.verification_runs(
    question_id,verifier_name,verdict,confidence,findings,verifier_id
  ) values (
    p_question_id,v_name,p_verdict,p_confidence,coalesce(p_findings,'{}'::jsonb),v_uid
  ) returning id into v_id;

  insert into uqi.audit_logs(actor_id,action,entity_type,entity_id,details)
  values(v_uid,'question_verification_recorded','question',p_question_id::text,
    jsonb_build_object('verdict',p_verdict,'confidence',p_confidence,'verificationId',v_id));

  return jsonb_build_object('recorded',true,'verificationId',v_id);
end;
$function$;

create or replace function uqi.review_question(
  p_question_id uuid,
  p_reviewer_id uuid,
  p_decision uqi.review_decision,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, uqi, auth, public
as $function$
declare
  v_uid uuid := auth.uid();
  v_question uqi.questions%rowtype;
  v_category text;
  v_expertise text[];
  v_qualified boolean;
  v_verifier uuid;
  v_safety_reviewer uuid;
  v_publication jsonb;
begin
  if v_uid is null then raise exception 'authentication_required'; end if;
  if p_reviewer_id is distinct from v_uid then raise exception 'reviewer_identity_mismatch'; end if;
  select * into v_question from uqi.questions where id=p_question_id for update;
  if not found then raise exception 'question_not_found'; end if;
  if v_question.status not in ('pending_review','verified','needs_update') then
    raise exception 'question_not_in_reviewable_state';
  end if;
  if length(trim(coalesce(p_notes,''))) < 20 then
    raise exception 'review_notes_required';
  end if;

  if exists (
    select 1 from uqi.audit_logs
    where action='question_draft_created' and entity_type='question'
      and entity_id=p_question_id::text and actor_id=p_reviewer_id
  ) then raise exception 'author_cannot_approve_own_question'; end if;

  select code into v_category from uqi.categories where id=v_question.category_id and active=true;
  if v_category is null then raise exception 'question_category_inactive'; end if;

  select expertise_categories,is_qualified
    into v_expertise,v_qualified
  from uqi.reviewer_profiles where user_id=p_reviewer_id;
  if not found or v_qualified is not true then raise exception 'reviewer_not_qualified'; end if;

  if v_category='islamic' then
    if not (v_expertise && array['islamic','islamic_studies']) and not ('all'=any(v_expertise)) then
      raise exception 'islamic_reviewer_expertise_required';
    end if;
  elsif not (v_category=any(v_expertise) or 'all'=any(v_expertise)) then
    raise exception 'reviewer_not_qualified_for_category';
  end if;

  if p_decision='approve' then
    select verifier_id into v_verifier
    from uqi.verification_runs
    where question_id=p_question_id and verdict='pass' and confidence>=0.90
    order by checked_at desc limit 1;
    if v_verifier is null then raise exception 'independent_pass_verification_required'; end if;
    if v_verifier=p_reviewer_id then raise exception 'verifier_cannot_approve_same_question'; end if;

    if v_question.target_audience in ('children','family') then
      select s.reviewer_id into v_safety_reviewer
      from uqi.question_safety_reviews s
      join uqi.reviewer_profiles rp on rp.user_id=s.reviewer_id
        and rp.is_qualified=true
        and ('all'=any(rp.expertise_categories) or 'child_safety'=any(rp.expertise_categories))
      where s.question_id=p_question_id and s.decision='approve'
      order by s.created_at desc limit 1;
      if v_question.content_safety_status<>'approved' or v_safety_reviewer is null then
        raise exception 'child_safety_approval_required';
      end if;
      if v_safety_reviewer in (p_reviewer_id,v_verifier) then
        raise exception 'child_safety_review_must_be_independent';
      end if;
    end if;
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
    update uqi.questions set status='rejected',updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','rejected');
  else
    update uqi.questions set status='needs_update',updated_at=now() where id=p_question_id;
    return jsonb_build_object('review_recorded',true,'status','needs_update');
  end if;
end;
$function$;

-- Route the existing admin RPC through the hardened review function.
-- Reviewer identity is always derived from the authenticated JWT, never a client argument.
create or replace function public.uqi_review_question(
  p_question_id uuid,
  p_decision text,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,auth,uqi
as $function$
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  return uqi.review_question(
    p_question_id,
    auth.uid(),
    p_decision::uqi.review_decision,
    p_notes
  );
end;
$function$;

-- The internal function accepts a reviewer_id parameter and must never be
-- directly executable by API roles. Only the trusted wrapper supplies auth.uid().
revoke all on function uqi.review_question(uuid,uuid,uqi.review_decision,text)
  from public,anon,authenticated;
revoke all on function public.uqi_review_question(uuid,text,text) from public,anon;
grant execute on function public.uqi_review_question(uuid,text,text) to authenticated;

create or replace function public.uqi_admin_review_child_safety(
  p_question_id uuid,p_decision text,p_notes text
)
returns jsonb
language sql
security invoker
set search_path=pg_catalog,public,uqi
as $function$
  select uqi.uqi_admin_review_child_safety(p_question_id,p_decision,p_notes);
$function$;

revoke all on function uqi.uqi_admin_review_child_safety(uuid,text,text) from public,anon;
revoke all on function uqi.uqi_admin_record_verification(uuid,text,numeric,jsonb) from public,anon;
revoke all on function public.uqi_admin_review_child_safety(uuid,text,text) from public,anon;
grant execute on function uqi.uqi_admin_review_child_safety(uuid,text,text) to authenticated;
grant execute on function uqi.uqi_admin_record_verification(uuid,text,numeric,jsonb) to authenticated;
grant execute on function public.uqi_admin_review_child_safety(uuid,text,text) to authenticated;
