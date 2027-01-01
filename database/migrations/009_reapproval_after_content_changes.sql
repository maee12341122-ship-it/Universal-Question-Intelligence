create or replace function uqi.invalidate_approved_question_content()
returns trigger
language plpgsql
set search_path = pg_catalog, uqi, public
as $$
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
  ) then
    new.status := 'needs_update';
    new.approved_at := null;
    new.verified_at := null;
    new.updated_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists questions_content_invalidation on uqi.questions;
create trigger questions_content_invalidation
before update on uqi.questions
for each row execute function uqi.invalidate_approved_question_content();

create or replace function uqi.invalidate_approved_question_child_change()
returns trigger
language plpgsql
set search_path = pg_catalog, uqi, public
as $$
declare
  v_question_id uuid;
begin
  if tg_op='DELETE' then
    v_question_id := old.question_id;
  else
    v_question_id := new.question_id;
  end if;

  update uqi.questions
    set status='needs_update',
        approved_at=null,
        verified_at=null,
        updated_at=now()
    where id=v_question_id and status='approved';

  if tg_op='DELETE' then return old; else return new; end if;
end;
$$;

drop trigger if exists question_options_invalidation on uqi.question_options;
create trigger question_options_invalidation
after insert or update or delete on uqi.question_options
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_hints_invalidation on uqi.question_hints;
create trigger question_hints_invalidation
after insert or update or delete on uqi.question_hints
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_sources_invalidation on uqi.question_sources;
create trigger question_sources_invalidation
after insert or update or delete on uqi.question_sources
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_translations_invalidation on uqi.question_translations;
create trigger question_translations_invalidation
after insert or update or delete on uqi.question_translations
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_answer_variants_invalidation on uqi.question_answer_variants;
create trigger question_answer_variants_invalidation
after insert or update or delete on uqi.question_answer_variants
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_difficulty_assessments_invalidation on uqi.question_difficulty_assessments;
create trigger question_difficulty_assessments_invalidation
after insert or update or delete on uqi.question_difficulty_assessments
for each row execute function uqi.invalidate_approved_question_child_change();

drop trigger if exists question_tag_links_invalidation on uqi.question_tag_links;
create trigger question_tag_links_invalidation
after insert or update or delete on uqi.question_tag_links
for each row execute function uqi.invalidate_approved_question_child_change();

create or replace function uqi.publish_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = uqi, public, pg_catalog
as $$
declare
  v_result jsonb;
  v_updated_at timestamptz;
begin
  select updated_at into v_updated_at
    from uqi.questions where id=p_question_id;
  if not found then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('question_not_found')));
  end if;

  v_result := uqi.validate_question_for_approval(p_question_id);
  if coalesce((v_result->>'valid')::boolean,false) is not true then
    return jsonb_build_object('published',false,'validation',v_result);
  end if;

  if not exists (
    select 1 from uqi.verification_runs
    where question_id=p_question_id and verdict='pass'
      and confidence >= 0.90 and checked_at >= v_updated_at
  ) then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('verification_is_stale_after_content_change')));
  end if;

  if not exists (
    select 1 from uqi.question_reviews
    where question_id=p_question_id and decision='approve'
      and created_at >= v_updated_at
  ) then
    return jsonb_build_object('published',false,'validation',jsonb_build_object('valid',false,'errors',jsonb_build_array('human_review_is_stale_after_content_change')));
  end if;

  perform set_config('uqi.publish_gate','passed',true);
  update uqi.questions
    set status='approved', approved_at=now(), verified_at=now(), updated_at=now()
    where id=p_question_id;
  return jsonb_build_object('published',true,'question_id',p_question_id);
end;
$$;

revoke all on function uqi.publish_question(uuid) from public, anon, authenticated;
grant execute on function uqi.publish_question(uuid) to service_role;
