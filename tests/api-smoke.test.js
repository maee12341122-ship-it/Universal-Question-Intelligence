import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import net from 'node:net';

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function reservePort() {
  const server = net.createServer();
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  const { port } = server.address();
  await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  return port;
}

async function waitForHealth(url, child) {
  const deadline = Date.now() + 8000;
  let lastError;
  while (Date.now() < deadline) {
    if (child.exitCode !== null) throw new Error(`UQI API exited early with code ${child.exitCode}`);
    try {
      const response = await fetch(`${url}/health`);
      if (response.ok) return response.json();
    } catch (error) {
      lastError = error;
    }
    await wait(80);
  }
  throw new Error(`UQI API did not become healthy: ${lastError?.message || 'timeout'}`);
}

test('UQI API starts, serves dashboard/meta and rejects unauthenticated protected endpoints', { timeout: 15000 }, async (t) => {
  const port = await reservePort();
  const base = `http://127.0.0.1:${port}`;
  const child = spawn(process.execPath, ['apps/api/src/server-v3.js'], {
    cwd: process.cwd(),
    env: {
      ...process.env,
      HOST: '127.0.0.1',
      PORT: String(port),
      SUPABASE_URL: '',
      SUPABASE_SECRET_KEY: '',
      SUPABASE_PUBLISHABLE_KEY: '',
      API_ADMIN_KEY: '',
    },
    stdio: ['ignore', 'ignore', 'pipe'],
  });
  let stderr = '';
  child.stderr.setEncoding('utf8');
  child.stderr.on('data', (chunk) => { stderr += chunk; });
  t.after(async () => {
    if (child.exitCode === null) child.kill('SIGTERM');
    await Promise.race([
      new Promise((resolve) => child.once('exit', resolve)),
      wait(1500),
    ]);
  });

  const health = await waitForHealth(base, child);
  assert.equal(health.ok, true);
  assert.equal(health.databaseConfigured, false);

  const metaResponse = await fetch(`${base}/api/v1/meta`);
  assert.equal(metaResponse.status, 200);
  const meta = await metaResponse.json();
  assert.deepEqual(meta.difficulties, [1, 2, 3, 4, 5]);
  assert.ok(meta.categories.includes('science'));

  const dashboardResponse = await fetch(`${base}/admin`);
  assert.equal(dashboardResponse.status, 200);
  const dashboard = await dashboardResponse.text();
  assert.match(dashboard, /مركز ذكاء الأسئلة/);

  const questionFeed = await fetch(`${base}/api/v1/questions`);
  assert.equal(questionFeed.status, 401);

  const answerCheck = await fetch(`${base}/api/v1/answers/check`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ ticket: 'uqi_ticket_test', optionOrder: 1 }),
  });
  assert.equal(answerCheck.status, 401);

  const adminOverview = await fetch(`${base}/api/v1/admin/overview`);
  assert.equal(adminOverview.status, 401);
  assert.equal(stderr, '');
});
