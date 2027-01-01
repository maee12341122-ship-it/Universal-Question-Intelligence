-- Add supporting indexes for foreign keys identified by Supabase's database linter.
-- These indexes improve joins and parent-row updates/deletes without changing data or access policies.

CREATE INDEX IF NOT EXISTS game_hint_policies_difficulty_idx
  ON uqi.game_hint_policies (difficulty);

CREATE INDEX IF NOT EXISTS game_stage_questions_question_id_idx
  ON uqi.game_stage_questions (question_id);

CREATE INDEX IF NOT EXISTS game_stages_game_engine_idx
  ON uqi.game_stages (game_code, engine_code);

CREATE INDEX IF NOT EXISTS game_stages_target_difficulty_idx
  ON uqi.game_stages (target_difficulty);

CREATE INDEX IF NOT EXISTS question_delivery_tickets_question_id_idx
  ON uqi.question_delivery_tickets (question_id);

CREATE INDEX IF NOT EXISTS stage_attempt_results_game_code_idx
  ON uqi.stage_attempt_results (game_code);

CREATE INDEX IF NOT EXISTS stage_attempt_results_question_id_idx
  ON uqi.stage_attempt_results (question_id);

CREATE INDEX IF NOT EXISTS stage_attempt_results_stage_id_idx
  ON uqi.stage_attempt_results (stage_id);

CREATE INDEX IF NOT EXISTS stage_attempt_results_ticket_id_idx
  ON uqi.stage_attempt_results (ticket_id);

CREATE INDEX IF NOT EXISTS stage_attempt_tickets_game_code_idx
  ON uqi.stage_attempt_tickets (game_code);

CREATE INDEX IF NOT EXISTS stage_attempt_tickets_question_id_idx
  ON uqi.stage_attempt_tickets (question_id);

CREATE INDEX IF NOT EXISTS stage_attempt_tickets_stage_id_idx
  ON uqi.stage_attempt_tickets (stage_id);
