import http from 'node:http';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { CATEGORIES, DIFFICULTIES, STATUSES, validateQuestion, normalizeForExactDuplicate } from '../../../packages/core/src/question-quality.js';

const host = process.env.HOST || '127.0.0.1';
const port = Number(process.env.PORT || 8080);
const maxBodyBytes = 64 * 1024;
const rateLimitPerMinute = Math.max(10, Number(process.env.RATE_LIMIT_PER_MINUTE || 120));
const allowedOrigins = new Set((process.env.ALLOWED_ORIGINS || '').split(',').map((value) => value.trim()).filter(Boolean));
const rateBuckets = new Map();
const supabaseUrl = process.env.SUPABASE_URL?.replace(/\/$/, '');
const supabaseSecretKey = process.env.SUPABASE_SECRET_KEY;
const adminApiKey = process.env.API_ADMIN_KEY;

class HttpError extends Error {
  constructor(status, code) { super(code); this.status = status; this.code = code; }
}

function json(res, status, payload) {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(payload));
}

function setSecurityHeaders(req, res) {
  res.setHeader('x-content-type-options', 'nosniff');
  res.setHeader('x-frame-options', 'DENY');
  res.setHeader('referrer-policy', 'no-referrer');
  res.setHeader('cache-control', 'no-store');
  res.setHeader('content-security-policy', "default-src 'none'; frame-ancestors 'none'");
  const origin = req.headers.origin;
  if (origin && allowedOrigins.has(origin)) {
    res.setHeader('access-control-allow-origin', origin);
    res.setHeader('vary', 'Origin');
    res.setHeader('access-control-allow-headers', 'authorization,content-type,x-uqi-game-key');
    res.setHeader('access-control-allow-methods', 'GET,POST,OPTIONS');
  }
}

function checkRateLimit(req) {
  const forwarded = req.headers['x-forwarded-for'];
  const trustedProxy = process.env.TRUST_PROXY === 'true';
  const address = (trustedProxy && typeof forwarded === 'string' ? forwarded.split(',')[0].trim() : req.socket.remoteAddress) || 'unknown';
  const now = Date.now();
  const current = rateBuckets.get(address);
  if (!current || now - current.startedAt >= 60_000) {
    rateBuckets.set(address, { startedAt: now, count: 1 });
    return;
  }
  current.count += 1;
  if (current.count > rateLimitPerMinute) throw new HttpError(429, 'rate_limit_exceeded');
  if (rateBuckets.size > 10_000) {
    for (const [key, value] of rateBuckets) if (now - value.startedAt >= 60_000) rateBuckets.delete(key);
  }
}

async function readJson(req) {
  const contentLength = Number(req.headers['content-length'] || 0);
  if (contentLength > maxBodyBytes) throw new HttpError(413, 'payload_too_large');
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > maxBodyBytes) throw new HttpError(413, 'payload_too_large');
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')); }
  catch { throw new HttpError(400, 'invalid_json'); }
}

function requireDatabase() {
  if (!supabaseUrl || !supabaseSecretKey) throw new HttpError(503, 'database_not_configured');
}

async function supabaseRequest(resource, params = {}, { method = 'GET', body, prefer = 'return=representation' } = {}) {
  requireDatabase();
  const url = new URL('/rest/v1/' + resource, supabaseUrl);
  for (const [key, value] of Object.entries(params)) {
    if (value !== undefined && value !== null) url.searchParams.set(key, String(value));
  }
  const headers = {
    apikey: supabaseSecretKey,
    authorization: 'Bearer ' + supabaseSecretKey,
    'accept-profile': 'uqi',
    'content-profile': 'uqi',
    accept: 'application/json',
  };
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (prefer) headers.prefer = prefer;
  const response = await fetch(url, {
    method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(12_000),
  });
  const text = await response.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = null; }
  if (!response.ok) {
    const error = new Error('Supabase Data API returned ' + response.status);
    error.status = response.status;
    error.dbCode = data?.code;
    throw error;
  }
  return data;
}

function bearerToken(req) {
  const match = /^Bearer\s+(.+)$/i.exec(req.headers.authorization || '');
  return match?.[1] || req.headers['x-uqi-game-key'] || '';
}

function sha256(value) { return createHash('sha256').update(value).digest('hex'); }

async function requireGame(req) {
  const token = bearerToken(req);
  if (typeof token !== 'string' || !token.startsWith('uqi_live_')) throw new HttpError(401, 'game_key_required');
  const keys = await supabaseRequest('game_api_keys', {
    select: 'id,game_id,expires_at,revoked_at',
    key_hash: 'eq.' + sha256(token),
    limit: 1,
  });
  const key = keys?.[0];
  if (!key || key.revoked_at || (key.expires_at && Date.parse(key.expires_at) <= Date.now())) {
    throw new HttpError(401, 'invalid_or_expired_game_key');
  }
  const games = await supabaseRequest('game_integrations', {
    select: 'id,game_key,display_name,active,allowed_categories,allowed_languages,rate_limit_per_minute',
    id: 'eq.' + key.game_id,
    active: 'eq.true',
    limit: 1,
  });
  if (!games?.[0]) throw new HttpError(403, 'game_integration_disabled');
  return { game: games[0], keyId: key.id };
}

function requireAdmin(req) {
  if (!adminApiKey) throw new HttpError(503, 'admin_api_key_not_configured');
  const supplied = bearerToken(req);
  const left = Buffer.from(String(supplied));
  const right = Buffer.from(String(adminApiKey));
  if (left.length !== right.length || !timingSafeEqual(left, right)) throw new HttpError(401, 'admin_authorization_required');
}

function asInteger(value, fallback, min, max) {
  if (value === null || value === undefined || value === '') return fallback;
  const number = Number(value);
  if (!Number.isInteger(number) || number < min || number > max) throw new HttpError(400, 'invalid_numeric_parameter');
  return number;
}

function assertGameAllowsQuestion(game, categoryCode, language) {
  if (!game.allowed_categories?.includes(categoryCode)) throw new HttpError(403, 'category_not_allowed_for_game');
  if (!game.allowed_languages?.includes(language)) throw new HttpError(403, 'language_not_allowed_for_game');
}

async function route(req, res) {
  const url = new URL(req.url || '/', 'http://uqi.local');
  if (req.method === 'OPTIONS') { res.writeHead(204).end(); return; }

  if (req.method === 'GET' && url.pathname === '/health') {
    return json(res, 200, { ok: true, service: 'uqi-api', version: '0.2.0', databaseConfigured: Boolean(supabaseUrl && supabaseSecretKey) });
  }

  if (req.method === 'GET' && url.pathname === '/api/v1/meta') {
    return json(res, 200, { categories: CATEGORIES, difficulties: DIFFICULTIES, statuses: STATUSES });
  }

  if (req.method === 'GET' && url.pathname === '/api/v1/health/ready') {
    const categories = await supabaseRequest('categories', { select: 'code', active: 'eq.true', limit: 10 });
    return json(res, 200, { ready: true, activeCategories: categories?.length ?? 0 });
  }

  if (req.method === 'POST' && url.pathname === '/api/v1/questions/validate') {
    const result = validateQuestion(await readJson(req));
    return json(res, result.valid ? 200 : 422, result);
  }

  if (req.method === 'GET' && url.pathname === '/api/v1/questions') {
    const { game } = await requireGame(req);
    const categoryCode = url.searchParams.get('category');
    const difficulty = asInteger(url.searchParams.get('difficulty'), null, 1, 5);
    const language = url.searchParams.get('language') || 'ar';
    const limit = asInteger(url.searchParams.get('limit'), 10, 1, 50);
    const offset = asInteger(url.searchParams.get('offset'), 0, 0, 100_000);
    if (!['ar', 'en'].includes(language)) throw new HttpError(400, 'unsupported_language');
    if (categoryCode && !CATEGORIES.includes(categoryCode)) throw new HttpError(400, 'unsupported_category');
    if (categoryCode) assertGameAllowsQuestion(game, categoryCode, language);
    else if (!game.allowed_languages?.includes(language)) throw new HttpError(403, 'language_not_allowed_for_game');

    const categoryRows = await supabaseRequest('categories', {
      select: 'id,code', active: 'eq.true', code: 'in.(' + game.allowed_categories.join(',') + ')',
    });
    const categoryCodeById = new Map((categoryRows || []).map((item) => [item.id, item.code]));
    const params = {
      select: 'id,category_id,question_type,difficulty,language,question_text,as_of_at,valid_until,question_options(option_order,option_text),question_hints(hint_order,hint_text)',
      status: 'eq.approved',
      language: 'eq.' + language,
      order: 'id.asc',
      limit,
      offset,
    };
    if (difficulty !== null) params.difficulty = 'eq.' + difficulty;
    if (categoryCode) {
      const category = categoryRows?.find((item) => item.code === categoryCode);
      if (!category) throw new HttpError(403, 'category_not_allowed_for_game');
      params.category_id = 'eq.' + category.id;
    } else if (categoryRows?.length) {
      params.category_id = 'in.(' + categoryRows.map((item) => item.id).join(',') + ')';
    } else {
      return json(res, 200, { data: [], page: { limit, offset, nextOffset: null } });
    }

    let questions = await supabaseRequest('questions', params);
    questions = (questions || []).filter((question) => !question.valid_until || Date.parse(question.valid_until) > Date.now());
    // The feed intentionally omits correct answers, explanations and evidence answer keys.
    const safeQuestions = questions.map((question) => ({
      id: question.id,
      category: categoryCodeById.get(question.category_id),
      categoryId: question.category_id,
      type: question.question_type,
      difficulty: question.difficulty,
      language: question.language,
      question: question.question_text,
      asOf: question.as_of_at,
      options: (question.question_options || []).sort((a, b) => a.option_order - b.option_order).map(({ option_order, option_text }) => ({ order: option_order, text: option_text })),
      hints: (question.question_hints || []).sort((a, b) => a.hint_order - b.hint_order).map(({ hint_order, hint_text }) => ({ order: hint_order, text: hint_text })),
    }));
    return json(res, 200, { data: safeQuestions, page: { limit, offset, nextOffset: safeQuestions.length === limit ? offset + limit : null } });
  }

  if (req.method === 'POST' && url.pathname === '/api/v1/answers/check') {
    const { game } = await requireGame(req);
    const body = await readJson(req);
    if (typeof body.questionId !== 'string' || !/^[0-9a-f-]{36}$/i.test(body.questionId)) throw new HttpError(400, 'invalid_question_id');
    if (body.answer === undefined && body.optionOrder === undefined) throw new HttpError(400, 'answer_required');
    const questions = await supabaseRequest('questions', {
      select: 'id,category_id,question_type,language,correct_answer,explanation,valid_until',
      id: 'eq.' + body.questionId, status: 'eq.approved', limit: 1,
    });
    const question = questions?.[0];
    if (!question || (question.valid_until && Date.parse(question.valid_until) <= Date.now())) throw new HttpError(404, 'published_question_not_found');
    const categories = await supabaseRequest('categories', { select: 'code', id: 'eq.' + question.category_id, limit: 1 });
    assertGameAllowsQuestion(game, categories?.[0]?.code, question.language);

    let isCorrect = false;
    if (question.question_type === 'multiple_choice' && body.optionOrder !== undefined) {
      const optionOrder = asInteger(body.optionOrder, null, 1, 4);
      const options = await supabaseRequest('question_options', {
        select: 'is_correct', question_id: 'eq.' + question.id, option_order: 'eq.' + optionOrder, limit: 1,
      });
      if (!options?.[0]) throw new HttpError(400, 'invalid_option');
      isCorrect = options[0].is_correct === true;
    } else {
      const submitted = normalizeForExactDuplicate(body.answer);
      const canonical = normalizeForExactDuplicate(question.correct_answer);
      isCorrect = Boolean(submitted && submitted === canonical);
      if (!isCorrect) {
        const variants = await supabaseRequest('question_answer_variants', { select: 'answer_text', question_id: 'eq.' + question.id });
        isCorrect = (variants || []).some((variant) => normalizeForExactDuplicate(variant.answer_text) === submitted);
      }
    }

    await supabaseRequest('rpc/record_question_attempt', {}, {
      method: 'POST',
      body: {
        p_question_id: question.id,
        p_game_key: game.game_key,
        p_is_correct: isCorrect,
        p_hint_used: asInteger(body.hintUsed, 0, 0, 3),
        p_response_ms: body.responseMs === undefined ? null : asInteger(body.responseMs, null, 0, 3_600_000),
      },
      prefer: 'return=minimal',
    });
    return json(res, 200, { questionId: question.id, isCorrect, explanation: question.explanation || null });
  }

  if (req.method === 'POST' && url.pathname === '/api/v1/admin/games') {
    requireAdmin(req);
    const body = await readJson(req);
    const gameKey = String(body.gameKey || '').trim();
    const displayName = String(body.displayName || '').trim();
    if (!/^[a-z0-9][a-z0-9_-]{2,48}$/.test(gameKey)) throw new HttpError(400, 'game_key_must_be_lowercase_slug');
    if (displayName.length < 2 || displayName.length > 80) throw new HttpError(400, 'invalid_display_name');
    const allowedCategories = Array.isArray(body.allowedCategories) ? [...new Set(body.allowedCategories)] : CATEGORIES;
    const allowedLanguages = Array.isArray(body.allowedLanguages) ? [...new Set(body.allowedLanguages)] : ['ar', 'en'];
    if (!allowedCategories.length || allowedCategories.some((item) => !CATEGORIES.includes(item))) throw new HttpError(400, 'invalid_allowed_categories');
    if (!allowedLanguages.length || allowedLanguages.some((item) => !['ar', 'en'].includes(item))) throw new HttpError(400, 'invalid_allowed_languages');

    const games = await supabaseRequest('game_integrations', { select: 'id,game_key,display_name,active', on_conflict: 'game_key' }, {
      method: 'POST',
      body: [{ game_key: gameKey, display_name: displayName, allowed_categories: allowedCategories, allowed_languages: allowedLanguages, active: true }],
      prefer: 'return=representation,resolution=merge-duplicates',
    });
    const game = games?.[0];
    if (!game?.id) throw new HttpError(502, 'game_registration_failed');

    const apiKey = 'uqi_live_' + randomBytes(32).toString('base64url');
    await supabaseRequest('game_api_keys', {}, {
      method: 'POST',
      body: [{ game_id: game.id, key_prefix: apiKey.slice(0, 16), key_hash: sha256(apiKey) }],
      prefer: 'return=minimal',
    });
    return json(res, 201, {
      game: { id: game.id, gameKey: game.game_key, displayName: game.display_name },
      apiKey,
      warning: 'Copy this key now. It is shown only once.',
    });
  }

  throw new HttpError(404, 'not_found');
}

const server = http.createServer(async (req, res) => {
  setSecurityHeaders(req, res);
  try {
    checkRateLimit(req);
    await route(req, res);
  } catch (error) {
    if (res.headersSent) return res.end();
    const status = error instanceof HttpError ? error.status : (error.status >= 400 && error.status < 500 ? 502 : 500);
    const code = error instanceof HttpError ? error.code : 'internal_error';
    if (!(error instanceof HttpError)) {
      process.stderr.write('[uqi-api] internal_error; upstream=' + (error.status || 'unknown') + '; dbCode=' + (error.dbCode || 'unknown') + '\n');
    }
    json(res, status, { error: code });
  }
});

server.listen(port, host, () => process.stdout.write('UQI API listening on http://' + host + ':' + port + '\n'));
