create or replace function uqi.set_question_fingerprints()
returns trigger
language plpgsql
set search_path = pg_catalog, uqi, public
as $$
begin
  new.exact_hash := extensions.digest(uqi.normalize_question_text(new.question_text), 'sha256');
  new.updated_at := now();
  return new;
end;
$$;
