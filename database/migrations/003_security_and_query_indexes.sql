-- Security and query-plan cleanup after the initial advisory scan.
alter extension pg_trgm set schema uqi;
alter function uqi.normalize_question_text(text) set search_path = pg_catalog;

create index if not exists audit_logs_actor_id_idx on uqi.audit_logs(actor_id);
create index if not exists game_api_keys_created_by_idx on uqi.game_api_keys(created_by);
create index if not exists game_api_keys_game_id_idx on uqi.game_api_keys(game_id);
create index if not exists generation_batches_category_id_idx on uqi.generation_batches(category_id);
create index if not exists generation_jobs_batch_id_idx on uqi.generation_jobs(batch_id);
create index if not exists generation_jobs_result_question_id_idx on uqi.generation_jobs(result_question_id);
create index if not exists question_analytics_game_key_idx on uqi.question_analytics(game_key);
create index if not exists question_content_revisions_changed_by_idx on uqi.question_content_revisions(changed_by);
create index if not exists question_difficulty_assessments_assessed_difficulty_idx
  on uqi.question_difficulty_assessments(assessed_difficulty);
create index if not exists question_reviews_question_id_idx on uqi.question_reviews(question_id);
create index if not exists question_reviews_reviewer_id_idx on uqi.question_reviews(reviewer_id);
create index if not exists question_tag_links_tag_id_idx on uqi.question_tag_links(tag_id);
create index if not exists verification_runs_question_id_idx on uqi.verification_runs(question_id);
