import http from 'node:http';
import { CATEGORIES, DIFFICULTIES, STATUSES, validateQuestion } from '../../../packages/core/src/question.js';

const host = process.env.HOST || '127.0.0.1';
const port = Number(process.env.PORT || 8080);

const server = http.createServer((req, res) => {
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.setHeader('x-content-type-options', 'nosniff');
  res.setHeader('cache-control', 'no-store');
  if (req.method === 'GET' && req.url === '/health') {
    res.writeHead(200).end(JSON.stringify({ ok: true, service: 'uqi-api', version: '0.1.0' }));
    return;
  }
  if (req.method === 'GET' && req.url === '/api/v1/meta') {
    res.writeHead(200).end(JSON.stringify({ categories: CATEGORIES, difficulties: DIFFICULTIES, statuses: STATUSES }));
    return;
  }
  if (req.method === 'POST' && req.url === '/api/v1/questions/validate') {
    let body = '';
    req.on('data', chunk => { body += chunk; if (body.length > 256_000) req.destroy(); });
    req.on('end', () => {
      try {
        const result = validateQuestion(JSON.parse(body));
        res.writeHead(result.valid ? 200 : 422).end(JSON.stringify(result));
      } catch {
        res.writeHead(400).end(JSON.stringify({ valid: false, errors: ['invalid JSON body'] }));
      }
    });
    return;
  }
  res.writeHead(404).end(JSON.stringify({ error: 'not_found' }));
});

server.listen(port, host, () => process.stdout.write(`UQI API listening on http://${host}:${port}\n`));
