import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { CATEGORIES, DIFFICULTIES, STATUSES, normalizeForExactDuplicate, validateQuestion } from '../../../packages/core/src/question-quality.js';

const HOST = process.env.HOST || '0.0.0.0';
const PORT = Number(process.env.PORT || 8080);
const URL_BASE = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const SECRET = process.env.SUPABASE_SECRET_KEY || '';
const PUBLISHABLE = process.env.SUPABASE_PUBLISHABLE_KEY || '';
const ADMIN_KEY = process.env.API_ADMIN_KEY || '';
const BODY_LIMIT = 64 * 1024;
const LIMIT = Math.max(10, Number(process.env.RATE_LIMIT_PER_MINUTE || 120));
const origins = new Set((process.env.ALLOWED_ORIGINS || '').split(',').map(x => x.trim()).filter(Boolean));
const buckets = new Map();

class HttpError extends Error { constructor(status, code) { super(code); this.status = status; this.code = code; } }
const send = (res, status, value) => { res.writeHead(status, { 'content-type':'application/json; charset=utf-8' }); res.end(JSON.stringify(value)); };
const hash = value => createHash('sha256').update(value).digest('hex');

function headers(req, res) {
  res.setHeader('x-content-type-options','nosniff');
  res.setHeader('x-frame-options','DENY');
  res.setHeader('referrer-policy','no-referrer');
  res.setHeader('cache-control','no-store');
  const origin = req.headers.origin;
  if (origin && origins.has(origin)) {
    res.setHeader('access-control-allow-origin',origin);
    res.setHeader('vary','Origin');
    res.setHeader('access-control-allow-headers','authorization,content-type,x-uqi-game-key');
    res.setHeader('access-control-allow-methods','GET,POST,OPTIONS');
  }
}
function rateLimit(req) {
  const now=Date.now(), ip=req.socket.remoteAddress || 'unknown';
  let b=buckets.get(ip);
  if (!b || now-b.start>=60000) { b={start:now,count:0}; buckets.set(ip,b); }
  b.count++;
  if (b.count>LIMIT) throw new HttpError(429,'rate_limit_exceeded');
  if (buckets.size>10000) for (const [k,v] of buckets) if (now-v.start>=60000) buckets.delete(k);
}
async function body(req) {
  if (Number(req.headers['content-length']||0)>BODY_LIMIT) throw new HttpError(413,'payload_too_large');
  const chunks=[]; let size=0;
  for await (const chunk of req) { size+=chunk.length; if(size>BODY_LIMIT) throw new HttpError(413,'payload_too_large'); chunks.push(chunk); }
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { throw new HttpError(400,'invalid_json'); }
}
async function db(resource, params={}, method='GET', payload, prefer='return=representation') {
  if (!URL_BASE || !SECRET) throw new HttpError(503,'database_not_configured');
  const u=new URL('/rest/v1/'+resource,URL_BASE);
  for(const [k,v] of Object.entries(params)) if(v!==undefined && v!==null) u.searchParams.set(k,String(v));
  const h={apikey:SECRET,authorization:'Bearer '+SECRET,'accept-profile':'uqi','content-profile':'uqi',accept:'application/json'};
  if(payload!==undefined) h['content-type']='application/json';
  if(prefer) h.prefer=prefer;
  const r=await fetch(u,{method,headers:h,body:payload===undefined?undefined:JSON.stringify(payload),signal:AbortSignal.timeout(12000)});
  const raw=await r.text(); let data=null; try{data=raw?JSON.parse(raw):null;}catch{}
  if(!r.ok){const e=new Error('Supabase '+r.status);e.status=r.status;e.dbCode=data?.code;throw e;}
  return data;
}
function token(req) { const m=/^Bearer\s+(.+)$/i.exec(req.headers.authorization||''); return m?.[1] || req.headers['x-uqi-game-key'] || ''; }
function int(value,fallback,min,max) { if(value==null||value==='')return fallback;const n=Number(value);if(!Number.isInteger(n)||n<min||n>max)throw new HttpError(400,'invalid_numeric_parameter');return n; }
async function gameAuth(req) {
  const key=token(req);
  if(typeof key!=='string'||!key.startsWith('uqi_live_')) throw new HttpError(401,'game_key_required');
  const rows=await db('game_api_keys',{select:'id,game_id,expires_at,revoked_at',key_hash:'eq.'+hash(key),limit:1});
  const k=rows?.[0];
  if(!k||k.revoked_at||(k.expires_at&&Date.parse(k.expires_at)<=Date.now()))throw new HttpError(401,'invalid_or_expired_game_key');
  const games=await db('game_integrations',{select:'id,game_key,display_name,active,allowed_categories,allowed_languages',id:'eq.'+k.game_id,active:'eq.true',limit:1});
  if(!games?.[0])throw new HttpError(403,'game_integration_disabled');
  return games[0];
}
async function reviewerAuth(req) {
  const m=/^Bearer\s+(.+)$/i.exec(req.headers.authorization||'');
  if(!m?.[1])throw new HttpError(401,'reviewer_sign_in_required');
  if(!URL_BASE||!PUBLISHABLE)throw new HttpError(503,'publishable_key_not_configured');
  const r=await fetch(URL_BASE+'/auth/v1/user',{headers:{apikey:PUBLISHABLE,authorization:'Bearer '+m[1]},signal:AbortSignal.timeout(8000)});
  if(!r.ok)throw new HttpError(401,'reviewer_session_invalid');
  const user=await r.json();
  const profiles=await db('reviewer_profiles',{select:'user_id,display_name,expertise_categories,is_qualified',user_id:'eq.'+user.id,limit:1});
  const profile=profiles?.[0];
  if(!profile||!profile.is_qualified)throw new HttpError(403,'reviewer_not_authorized');
  return {user,profile};
}
function adminAuth(req) {
  if(!ADMIN_KEY)throw new HttpError(503,'admin_api_key_not_configured');
  const a=Buffer.from(token(req)),b=Buffer.from(ADMIN_KEY);
  if(a.length!==b.length||!timingSafeEqual(a,b))throw new HttpError(401,'admin_authorization_required');
}
async function handler(req,res) {
  const u=new URL(req.url||'/','http://uqi.local');
  if(req.method==='OPTIONS'){res.writeHead(204).end();return;}
  if(req.method==='GET'&&u.pathname==='/admin'){
    const html=await readFile(new URL('../../admin-dashboard/index.html',import.meta.url),'utf8');
    res.writeHead(200,{'content-type':'text/html; charset=utf-8','cache-control':'no-store'}).end(html);return;
  }
  if(req.method==='GET'&&u.pathname==='/health')return send(res,200,{ok:true,service:'uqi-api',version:'0.2.1',databaseConfigured:Boolean(URL_BASE&&SECRET)});
  if(req.method==='GET'&&u.pathname==='/api/v1/meta')return send(res,200,{categories:CATEGORIES,difficulties:DIFFICULTIES,statuses:STATUSES});
  if(req.method==='GET'&&u.pathname==='/api/v1/health/ready'){const cs=await db('categories',{select:'code',active:'eq.true',limit:10});return send(res,200,{ready:true,activeCategories:cs?.length||0});}
  if(req.method==='POST'&&u.pathname==='/api/v1/questions/validate'){const v=validateQuestion(await body(req));return send(res,v.valid?200:422,v);}

  if(req.method==='GET'&&u.pathname==='/api/v1/questions'){
    const game=await gameAuth(req),category=u.searchParams.get('category'),difficulty=int(u.searchParams.get('difficulty'),null,1,5),language=u.searchParams.get('language')||'ar',limit=int(u.searchParams.get('limit'),10,1,50),offset=int(u.searchParams.get('offset'),0,0,100000);
    if(!['ar','en'].includes(language)||!game.allowed_languages.includes(language))throw new HttpError(403,'language_not_allowed_for_game');
    if(category&&(!CATEGORIES.includes(category)||!game.allowed_categories.includes(category)))throw new HttpError(403,'category_not_allowed_for_game');
    const cs=await db('categories',{select:'id,code',active:'eq.true',code:'in.('+game.allowed_categories.join(',')+')'});
    const q={select:'id,category_id,question_type,difficulty,language,question_text,as_of_at,valid_until,question_options(option_order,option_text),question_hints(hint_order,hint_text)',status:'eq.approved',language:'eq.'+language,order:'id.asc',limit,offset};
    if(difficulty!==null)q.difficulty='eq.'+difficulty;
    if(category){const c=cs.find(x=>x.code===category);if(!c)throw new HttpError(403,'category_not_allowed_for_game');q.category_id='eq.'+c.id;}else q.category_id='in.('+cs.map(x=>x.id).join(',')+')';
    const codes=new Map(cs.map(x=>[x.id,x.code]));
    const rows=await db('questions',q);
    const safe=(rows||[]).filter(x=>!x.valid_until||Date.parse(x.valid_until)>Date.now()).map(x=>({id:x.id,category:codes.get(x.category_id),type:x.question_type,difficulty:x.difficulty,language:x.language,question:x.question_text,asOf:x.as_of_at,options:(x.question_options||[]).sort((a,b)=>a.option_order-b.option_order).map(o=>({order:o.option_order,text:o.option_text})),hints:(x.question_hints||[]).sort((a,b)=>a.hint_order-b.hint_order).map(h=>({order:h.hint_order,text:h.hint_text}))}));
    const expiresAt=new Date(Date.now()+10*60*1000).toISOString();
    const issued=safe.map(question=>({question,ticket:'uqi_ticket_'+randomBytes(32).toString('base64url')}));
    if(issued.length)await db('question_delivery_tickets',{},'POST',issued.map(x=>({ticket_hash:hash(x.ticket),question_id:x.question.id,game_key:game.game_key,expires_at:expiresAt})),'return=minimal');
    try{await db('question_delivery_tickets',{expires_at:'lt.'+new Date(Date.now()-86400000).toISOString()},'DELETE',undefined,'return=minimal');}catch{}
    const feed=issued.map(x=>({...x.question,ticket:x.ticket,ticketExpiresAt:expiresAt}));
    return send(res,200,{data:feed,page:{limit,offset,nextOffset:feed.length===limit?offset+limit:null}});
  }

  if(req.method==='POST'&&u.pathname==='/api/v1/answers/check'){
    const game=await gameAuth(req),b=await body(req);
    if(b.answer===undefined&&b.optionOrder===undefined)throw new HttpError(400,'answer_required');
    if(typeof b.ticket!=='string'||!b.ticket.startsWith('uqi_ticket_'))throw new HttpError(400,'answer_ticket_required');
    const consumedRaw=await db('rpc/consume_question_ticket',{},'POST',{p_ticket_hash:hash(b.ticket),p_game_key:game.game_key},'return=representation');
    const consumed=Array.isArray(consumedRaw)?consumedRaw[0]:consumedRaw;
    if(!consumed?.valid||!consumed.question_id)throw new HttpError(409,'answer_ticket_expired_or_already_used');
    const qs=await db('questions',{select:'id,category_id,question_type,language,correct_answer,explanation,valid_until',id:'eq.'+consumed.question_id,status:'eq.approved',limit:1});
    const q=qs?.[0];if(!q||(q.valid_until&&Date.parse(q.valid_until)<=Date.now()))throw new HttpError(404,'published_question_not_found');
    const cc=await db('categories',{select:'code',id:'eq.'+q.category_id,limit:1}),code=cc?.[0]?.code;
    if(!game.allowed_categories.includes(code)||!game.allowed_languages.includes(q.language))throw new HttpError(403,'game_not_allowed_for_question');
    let correct=false;
    if(q.question_type==='multiple_choice'&&b.optionOrder!==undefined){
      const n=int(b.optionOrder,null,1,4),os=await db('question_options',{select:'is_correct',question_id:'eq.'+q.id,option_order:'eq.'+n,limit:1});
      if(!os?.[0])throw new HttpError(400,'invalid_option');correct=os[0].is_correct===true;
    }else{
      const submitted=normalizeForExactDuplicate(b.answer),answer=normalizeForExactDuplicate(q.correct_answer);
      correct=Boolean(submitted&&submitted===answer);
      if(!correct){const vs=await db('question_answer_variants',{select:'answer_text',question_id:'eq.'+q.id});correct=(vs||[]).some(x=>normalizeForExactDuplicate(x.answer_text)===submitted);}
    }
    await db('rpc/record_question_attempt',{},'POST',{p_question_id:q.id,p_game_key:game.game_key,p_is_correct:correct,p_hint_used:int(b.hintUsed,0,0,3),p_response_ms:b.responseMs===undefined?null:int(b.responseMs,null,0,3600000)},'return=minimal');
    return send(res,200,{questionId:q.id,isCorrect:correct,explanation:q.explanation||null});
  }

  if(req.method==='GET'&&u.pathname==='/api/v1/admin/overview'){
    await reviewerAuth(req);const data=await db('rpc/get_admin_overview',{},'POST',{},'return=representation');return send(res,200,Array.isArray(data)?data[0]:data);
  }
  if(req.method==='GET'&&u.pathname==='/api/v1/admin/review-queue'){
    const {profile}=await reviewerAuth(req),e=profile.expertise_categories||[],allowed=e.includes('all')?CATEGORIES:CATEGORIES.filter(c=>e.includes(c)||(c==='islamic'&&e.includes('islamic_studies')));
    if(!allowed.length)return send(res,200,{data:[]});
    const cs=await db('categories',{select:'id,code',active:'eq.true',code:'in.('+allowed.join(',')+')'});
    const rows=await db('questions',{select:'id,category_id,question_text,correct_answer,question_type,difficulty,language,explanation,status,created_at,question_options(option_order,option_text,is_correct),question_hints(hint_order,hint_text),question_sources(source_title,source_url,publisher,source_type,evidence_excerpt,reliability_score,published_at,accessed_at),verification_runs(verifier_name,verdict,confidence,findings,checked_at),question_difficulty_assessments(assessed_difficulty,reasoning_steps,rationale,estimated_success_rate,observed_success_rate,sample_size,calibration_status),question_reviews(decision,notes,created_at,reviewer_id)',category_id:'in.('+cs.map(x=>x.id).join(',')+')',status:'in.(pending_review,verified,needs_update)',order:'created_at.asc',limit:60});
    const m=new Map(cs.map(x=>[x.id,x.code]));return send(res,200,{data:(rows||[]).map(x=>({...x,category:m.get(x.category_id)}))});
  }
  const quality=/^\/api\/v1\/admin\/questions\/([0-9a-f-]{36})\/quality$/i.exec(u.pathname);
  if(req.method==='GET'&&quality){await reviewerAuth(req);const v=await db('rpc/validate_question_for_approval',{},'POST',{p_question_id:quality[1]},'return=representation');return send(res,200,v);}
  const review=/^\/api\/v1\/admin\/questions\/([0-9a-f-]{36})\/review$/i.exec(u.pathname);
  if(req.method==='POST'&&review){const {user}=await reviewerAuth(req),b=await body(req);if(!['approve','reject','request_changes'].includes(b.decision))throw new HttpError(400,'invalid_review_decision');const v=await db('rpc/review_question',{},'POST',{p_question_id:review[1],p_reviewer_id:user.id,p_decision:b.decision,p_notes:String(b.notes||'').slice(0,2000)},'return=representation');return send(res,200,v);}
  if(req.method==='POST'&&u.pathname==='/api/v1/admin/games'){
    adminAuth(req);const b=await body(req),key=String(b.gameKey||'').trim(),name=String(b.displayName||'').trim();
    if(!/^[a-z0-9][a-z0-9_-]{2,48}$/.test(key)||name.length<2||name.length>80)throw new HttpError(400,'invalid_game_identity');
    const cats=Array.isArray(b.allowedCategories)?[...new Set(b.allowedCategories)]:CATEGORIES,langs=Array.isArray(b.allowedLanguages)?[...new Set(b.allowedLanguages)]:['ar','en'];
    if(!cats.length||cats.some(x=>!CATEGORIES.includes(x))||!langs.length||langs.some(x=>!['ar','en'].includes(x)))throw new HttpError(400,'invalid_game_permissions');
    const gs=await db('game_integrations',{select:'id,game_key,display_name,active',on_conflict:'game_key'},'POST',[{game_key:key,display_name:name,allowed_categories:cats,allowed_languages:langs,active:true}],'return=representation,resolution=merge-duplicates');
    const g=gs?.[0];if(!g?.id)throw new HttpError(502,'game_registration_failed');
    const apiKey='uqi_live_'+randomBytes(32).toString('base64url');
    await db('game_api_keys',{},'POST',[{game_id:g.id,key_prefix:apiKey.slice(0,16),key_hash:hash(apiKey)}],'return=minimal');
    return send(res,201,{game:{id:g.id,gameKey:g.game_key,displayName:g.display_name},apiKey,warning:'Copy this key now. It is shown once.'});
  }
  throw new HttpError(404,'not_found');
}
const server=http.createServer(async(req,res)=>{
  headers(req,res);
  try{rateLimit(req);await handler(req,res);}
  catch(e){if(res.headersSent)return res.end();const status=e instanceof HttpError?e.status:(e.status>=400&&e.status<500?502:500),code=e instanceof HttpError?e.code:'internal_error';if(!(e instanceof HttpError))process.stderr.write('[uqi-api] '+code+' upstream='+(e.status||'unknown')+' dbCode='+(e.dbCode||'unknown')+'\n');send(res,status,{error:code});}
});
server.listen(PORT,HOST,()=>process.stdout.write('UQI API listening on '+HOST+':'+PORT+'\n'));
