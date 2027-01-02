\set ON_ERROR_STOP on

-- This test runs only on the disposable PostgreSQL service used by CI.
-- These synthetic identities are fixtures, never production users or reviewers.

INSERT INTO auth.users(id) VALUES
  ('00000000-0000-4000-8000-000000000001'),
  ('00000000-0000-4000-8000-000000000002'),
  ('00000000-0000-4000-8000-000000000003'),
  ('00000000-0000-4000-8000-000000000004'),
  ('00000000-0000-4000-8000-000000000005');

SET ROLE service_role;
INSERT INTO uqi.author_profiles(user_id,display_name)
VALUES ('00000000-0000-4000-8000-000000000001','CI-only draft author');
RESET ROLE;

INSERT INTO uqi.reviewer_profiles(user_id,display_name,expertise_categories,is_qualified,qualification_note)
VALUES
  ('00000000-0000-4000-8000-000000000002','CI-only child safety reviewer',ARRAY['child_safety'],true,'Synthetic CI fixture only'),
  ('00000000-0000-4000-8000-000000000003','CI-only verifier',ARRAY['science','child_safety'],true,'Synthetic CI fixture only'),
  ('00000000-0000-4000-8000-000000000004','CI-only approver',ARRAY['science','child_safety'],true,'Synthetic CI fixture only');

CREATE TEMP TABLE test_payloads (
  label text primary key,
  payload jsonb not null
);
CREATE TEMP TABLE test_created_questions (
  label text primary key,
  question_id uuid not null
);
CREATE TEMP TABLE test_stage (
  stage_id uuid primary key
);
INSERT INTO test_stage(stage_id)
SELECT id FROM uqi.game_stages
WHERE game_code='little_genius' AND stage_number=1002
  AND engine_mode='multiple_choice' AND target_difficulty=1
  AND language='ar' AND stage_status='planned';
GRANT SELECT ON test_payloads,test_stage TO authenticated;
GRANT SELECT,INSERT ON test_created_questions TO authenticated;

INSERT INTO test_payloads(label,payload) VALUES
('child_mcq', '{
  "category":"science",
  "questionType":"multiple_choice",
  "difficulty":1,
  "language":"ar",
  "questionText":"كم عدد كواكب المجموعة الشمسية؟",
  "correctAnswer":"ثمانية",
  "explanation":"تضم المجموعة الشمسية ثمانية كواكب تدور حول الشمس.",
  "targetAudience":"children",
  "contentSafetyStatus":"unreviewed",
  "isSensitive":false,
  "ageMin":9,
  "ageMax":11,
  "contentTheme":"علوم: النظام الشمسي",
  "curriculumTag":"SCI-SOLAR-SYSTEM",
  "questionPayload":{
    "learningObjective":"تحديد عدد الكواكب في المجموعة الشمسية.",
    "skill":"استرجاع معلومة فلكية موثقة.",
    "ageBand":"9-11",
    "cognitiveProcess":"تذكر",
    "misconceptionTargeted":"اعتبار بلوتو كوكبا رئيسيا."
  },
  "options":[
    {"order":1,"text":"ثمانية","isCorrect":true},
    {"order":2,"text":"سبعة","isCorrect":false},
    {"order":3,"text":"تسعة","isCorrect":false},
    {"order":4,"text":"عشرة","isCorrect":false}
  ],
  "hints":[
    {"order":1,"text":"العدد أكبر من سبعة."},
    {"order":2,"text":"بلوتو لا يعد كوكبا رئيسيا."},
    {"order":3,"text":"ابدأ بعطارد وانته بنبتون."}
  ],
  "sources":[{
    "title":"Solar System Facts",
    "url":"https://science.nasa.gov/solar-system/solar-system-facts/",
    "publisher":"NASA",
    "type":"official",
    "evidenceExcerpt":"Our solar system has one star and eight planets.",
    "reliabilityNote":"Synthetic CI fixture; score is calibrated only within this disposable test."
  }],
  "difficultyAssessment":{
    "reasoningSteps":1,
    "rationale":"يتطلب السؤال تذكر معلومة علمية مباشرة واحدة.",
    "estimatedSuccessRate":null
  }
}'::jsonb),
('incomplete_true_false', '{
  "category":"science",
  "questionType":"true_false",
  "difficulty":1,
  "language":"ar",
  "questionText":"تدور الأرض حول الشمس.",
  "correctAnswer":"صح",
  "explanation":"تدور الأرض حول الشمس في مدار محدد.",
  "targetAudience":"general",
  "contentSafetyStatus":"unreviewed",
  "isSensitive":false,
  "options":[{"order":1,"text":"صح","isCorrect":true}],
  "hints":[
    {"order":1,"text":"فكر في حركة الأرض."},
    {"order":2,"text":"الأرض ليست ثابتة بالنسبة للشمس."},
    {"order":3,"text":"اختر العبارة الصحيحة."}
  ],
  "sources":[{
    "title":"Earth Facts",
    "url":"https://science.nasa.gov/earth/facts/",
    "publisher":"NASA",
    "type":"official",
    "evidenceExcerpt":"Earth orbits the Sun once every year.",
    "reliabilityNote":"Synthetic CI fixture."
  }],
  "difficultyAssessment":{
    "reasoningSteps":1,
    "rationale":"يتطلب السؤال تمييز حقيقة علمية مباشرة واحدة.",
    "estimatedSuccessRate":null
  }
}'::jsonb);

-- A signed-in user without an explicit author profile must not create drafts.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000005',false);
SET ROLE authenticated;
DO $assert_unauthorized_author$
DECLARE
  v_message text;
  v_payload jsonb;
BEGIN
  SELECT payload INTO v_payload FROM test_payloads WHERE label='child_mcq';
  BEGIN
    PERFORM public.uqi_admin_create_question(v_payload);
    RAISE EXCEPTION 'TEST_FAILED_unlisted_user_created_draft';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'author_not_authorized' THEN RAISE; END IF;
  END;
END
$assert_unauthorized_author$;
RESET ROLE;

-- An allowlisted author may create drafts, but cannot set a safety approval.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
SET ROLE authenticated;
INSERT INTO test_created_questions(label,question_id)
SELECT label,(public.uqi_admin_create_question(payload)->>'questionId')::uuid
FROM test_payloads;
DO $assert_author_cannot_approve_safety$
DECLARE
  v_message text;
  v_payload jsonb;
BEGIN
  SELECT payload INTO v_payload FROM test_payloads WHERE label='child_mcq';
  BEGIN
    PERFORM public.uqi_admin_create_question(
      jsonb_set(v_payload,'{contentSafetyStatus}','"approved"'::jsonb)
    );
    RAISE EXCEPTION 'TEST_FAILED_author_set_safety_approved';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'author_cannot_set_safety_decision' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_approve_safety$;
RESET ROLE;

-- Confirm imports remain drafts, with conservative unassessed source values.
SELECT
  1 / (count(*)=2)::int AS two_test_drafts_created,
  1 / bool_and(q.status='draft')::int AS all_imports_are_drafts,
  1 / bool_and(q.content_safety_status='unreviewed')::int AS all_safety_statuses_unreviewed,
  1 / bool_and(q.generated_by='authorized_author')::int AS all_records_marked_as_authored
FROM test_created_questions tc
JOIN uqi.questions q ON q.id=tc.question_id;

SELECT
  1 / (count(*)=1 AND min(reliability_score)=0.50)::int AS missing_source_scores_use_conservative_default
FROM uqi.question_sources
WHERE question_id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');

SELECT
  1 / (count(*)=1 AND min(estimated_success_rate) IS NULL)::int AS uncalibrated_success_rate_remains_null
FROM uqi.question_difficulty_assessments
WHERE question_id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');

-- Set the child question into a reviewable state only inside this ephemeral test.
UPDATE uqi.questions
SET status='pending_review',updated_at=now()
WHERE id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');

-- The author cannot verify, approve, queue or perform the separate safety review on their own question.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
SET ROLE authenticated;
DO $assert_author_cannot_verify$
DECLARE
  v_message text;
  v_question_id uuid;
BEGIN
  SELECT question_id INTO v_question_id FROM test_created_questions WHERE label='child_mcq';
  BEGIN
    PERFORM uqi.uqi_admin_record_verification(
      v_question_id,'pass',0.95,
      jsonb_build_object(
        'answerChecked',true,
        'sourceChecked',true,
        'hintsChecked',true,
        'difficultyChecked',true,
        'reviewNotes','CI test verifies author cannot self-verify this question.'
      )
    );
    RAISE EXCEPTION 'TEST_FAILED_author_verified_own_question';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'author_cannot_verify_own_question' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_verify$;

DO $assert_author_cannot_review$
DECLARE
  v_message text;
  v_question_id uuid;
BEGIN
  SELECT question_id INTO v_question_id FROM test_created_questions WHERE label='child_mcq';
  BEGIN
    PERFORM public.uqi_review_question(
      v_question_id,'approve','CI test verifies author cannot approve their own question.'
    );
    RAISE EXCEPTION 'TEST_FAILED_author_reviewed_own_question';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'author_cannot_approve_own_question' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_review$;

DO $assert_author_cannot_queue$
DECLARE
  v_message text;
  v_question_id uuid;
BEGIN
  SELECT question_id INTO v_question_id FROM test_created_questions WHERE label='child_mcq';
  BEGIN
    PERFORM uqi.uqi_admin_queue_question(v_question_id);
    RAISE EXCEPTION 'TEST_FAILED_author_queued_question';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'reviewer_not_authorized' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_queue$;

DO $assert_author_cannot_review_child_safety$
DECLARE
  v_message text;
  v_question_id uuid;
BEGIN
  SELECT question_id INTO v_question_id FROM test_created_questions WHERE label='child_mcq';
  BEGIN
    PERFORM uqi.uqi_admin_review_child_safety(
      v_question_id,'approve','CI test verifies author lacks child safety review role.'
    );
    RAISE EXCEPTION 'TEST_FAILED_author_approved_child_safety';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'child_safety_reviewer_required' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_review_child_safety$;
RESET ROLE;

-- Revert the reviewable status used for self-review denial tests; queue RPC accepts drafts.
UPDATE uqi.questions SET status='draft',updated_at=now()
WHERE id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');

-- A separate, qualified safety reviewer approves the child content.
UPDATE uqi.question_sources
SET reliability_score=0.90
WHERE question_id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');
UPDATE uqi.question_difficulty_assessments
SET estimated_success_rate=0.85,calibration_status='calibrated'
WHERE question_id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
SET ROLE authenticated;
SELECT uqi.uqi_admin_review_child_safety(
  (SELECT question_id FROM test_created_questions WHERE label='child_mcq'),
  'approve',
  'CI safety reviewer checked age language context and risks.'
);
RESET ROLE;

-- An independently qualified verifier queues and verifies the question.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',false);
SET ROLE authenticated;
SELECT 1 / (
  (uqi.uqi_admin_queue_question(
    (SELECT question_id FROM test_created_questions WHERE label='child_mcq')
  )->>'queued')::boolean
)::int AS approved_safety_question_queued;
SELECT uqi.uqi_admin_record_verification(
  (SELECT question_id FROM test_created_questions WHERE label='child_mcq'),
  'pass',
  0.95,
  jsonb_build_object(
    'answerChecked',true,
    'sourceChecked',true,
    'hintsChecked',true,
    'difficultyChecked',true,
    'reviewNotes','CI verifier opened evidence solved answer and checked hints.'
  )
);
RESET ROLE;

-- A third qualified reviewer approves; the publication gate must pass.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',false);
SET ROLE authenticated;
SELECT 1 / (
  ((public.uqi_review_question(
    (SELECT question_id FROM test_created_questions WHERE label='child_mcq'),
    'approve',
    'CI approver independently reviewed content evidence and safety.'
  )->'publication'->>'published')::boolean)
)::int AS independently_reviewed_question_published;
RESET ROLE;

SELECT 1 / (
  (SELECT status='approved' FROM uqi.questions
   WHERE id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq'))
)::int AS child_question_is_approved_only_after_full_review;

-- An author is not allowed to assign even an approved question to a stage.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
SET ROLE authenticated;
DO $assert_author_cannot_assign$
DECLARE
  v_message text;
  v_question_id uuid;
  v_stage_id uuid;
BEGIN
  SELECT question_id INTO v_question_id FROM test_created_questions WHERE label='child_mcq';
  SELECT stage_id INTO v_stage_id FROM test_stage;
  BEGIN
    PERFORM uqi.uqi_admin_assign_question_to_stage(v_stage_id,v_question_id,1::smallint);
    RAISE EXCEPTION 'TEST_FAILED_author_assigned_question_to_stage';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message <> 'reviewer_not_authorized' THEN RAISE; END IF;
  END;
END
$assert_author_cannot_assign$;
RESET ROLE;

-- A separate qualified reviewer may assign the approved question to a matching engine.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',false);
SET ROLE authenticated;
SELECT 1 / (
  ((uqi.uqi_admin_assign_question_to_stage(
    (SELECT stage_id FROM test_stage),
    (SELECT question_id FROM test_created_questions WHERE label='child_mcq'),
    1::smallint
  )->>'assigned')::boolean)
)::int AS approved_question_assigned_to_matching_engine;
RESET ROLE;

SELECT
  1 / ((SELECT count(*) FROM uqi.game_stage_questions
    WHERE stage_id=(SELECT stage_id FROM test_stage)
      AND question_id=(SELECT question_id FROM test_created_questions WHERE label='child_mcq')
      AND interaction_mode='multiple_choice')=1)::int AS matching_engine_assignment_recorded,
  1 / ((SELECT stage_status='pending_review' FROM uqi.game_stages
    WHERE id=(SELECT stage_id FROM test_stage)))::int AS assigned_stage_enters_review;

-- The database rejects a true/false item containing only one choice.
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',false);
SET ROLE authenticated;
SELECT 1 / (
  ((uqi.uqi_admin_queue_question(
    (SELECT question_id FROM test_created_questions WHERE label='incomplete_true_false')
  )->'errors') ? 'true_false_requires_two_distinct_options_and_one_correct')::int
)::int AS incomplete_true_false_is_rejected;
RESET ROLE;

-- Remove all synthetic users, profiles, questions and audit entries from this disposable database.
DELETE FROM uqi.audit_logs
WHERE actor_id IN (
  '00000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003',
  '00000000-0000-4000-8000-000000000004',
  '00000000-0000-4000-8000-000000000005'
);
DELETE FROM uqi.game_stage_questions
WHERE stage_id=(SELECT stage_id FROM test_stage);
UPDATE uqi.game_stages SET stage_status='planned',published_at=NULL,updated_at=now()
WHERE id=(SELECT stage_id FROM test_stage);
DELETE FROM uqi.questions
WHERE id IN (SELECT question_id FROM test_created_questions);
DELETE FROM uqi.reviewer_profiles
WHERE user_id IN (
  '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003',
  '00000000-0000-4000-8000-000000000004'
);
DELETE FROM uqi.author_profiles
WHERE user_id='00000000-0000-4000-8000-000000000001';
DELETE FROM auth.users
WHERE id IN (
  '00000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003',
  '00000000-0000-4000-8000-000000000004',
  '00000000-0000-4000-8000-000000000005'
);
SELECT
  1 / ((SELECT count(*) FROM uqi.questions)=0)::int AS disposable_questions_cleaned,
  1 / ((SELECT count(*) FROM uqi.reviewer_profiles WHERE is_qualified=true)=0)::int AS disposable_reviewers_cleaned,
  1 / ((SELECT count(*) FROM uqi.game_stage_questions)=0)::int AS disposable_stage_assignments_cleaned,
  1 / ((SELECT count(*) FROM uqi.game_stages WHERE stage_status='legacy_preserved')=2000)::int AS legacy_stage_slots_unchanged,
  1 / ((SELECT count(*) FROM uqi.game_stages WHERE stage_status='planned')=8000)::int AS planned_stage_slots_restored;
