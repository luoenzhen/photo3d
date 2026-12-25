// Runs server.ps1 against a stand-in for Meshy, so no key or credits are needed.
// node --test web/test/server.test.mjs
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import http from 'node:http';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const page = 'http://localhost:8331';
const model = Buffer.from([0x67, 0x6c, 0x54, 0x46, 0, 255, 128, 10, 13]);
const seen = [];
let fake, server;

before(async () => {
  fake = http.createServer(async (request, response) => {
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    seen.push({ url: request.url, key: request.headers.authorization, body: Buffer.concat(chunks).toString() });
    const json = (status, value) => {
      response.writeHead(status, { 'Content-Type': 'application/json' });
      response.end(JSON.stringify(value));
    };
    if (request.url.startsWith('/file.glb')) return response.end(model);
    if (request.headers.authorization !== 'Bearer good') return json(401, { message: 'Invalid API key' });
    if (request.method === 'POST') return json(202, { id: 'task-1', status: 'PENDING' });
    if (request.url === '/openapi/v2/tasks/none') return json(200, { id: 'none', status: 'PENDING', output: null });
    const link = `http://localhost:${fake.address().port}/file.glb?Signature=a%2Fb%2Bc~d&Expires=1`;
    json(200, { id: 'task-1', status: 'SUCCEEDED', output: { model_urls: { glb: link } } });
  });
  await new Promise(done => fake.listen(0, done));
  server = spawn(process.env.POWERSHELL ?? 'powershell', [
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', fileURLToPath(new URL('../server.ps1', import.meta.url)),
    '-Port', '8331', '-Api', `http://localhost:${fake.address().port}`, '-NoBrowser'], { stdio: ['ignore', 'pipe', 'inherit'] });
  await new Promise((done, fail) => {
    server.stdout.on('data', text => { process.stdout.write(text); if (/is running/.test(text)) done(); });
    server.on('exit', () => fail(new Error('The server stopped.')));
  });
});
after(() => { server.kill(); fake.close(); fake.closeAllConnections(); });

const get = (path, key = 'good') => fetch(page + path, { headers: { Authorization: 'Bearer ' + key } });

test('serves the page and its files only', async () => {
  for (const [path, type] of [['/', 'text/html'], ['/sample.glb', 'model/'], ['/vendor/model-viewer.min.js', 'text/javascript']]) {
    const reply = await fetch(page + path);
    assert.equal(reply.status, 200);
    assert.ok(reply.headers.get('content-type').startsWith(type));
    assert.ok((await reply.arrayBuffer()).byteLength > 1000);
  }
  assert.equal((await fetch(page + '/server.ps1')).status, 404);
});

test('passes a photo of several megabytes to Meshy unchanged', async () => {
  const body = JSON.stringify({ image_url: 'data:image/jpeg;base64,' + 'A'.repeat(5_000_000) });
  const reply = await fetch(page + '/api/image-to-3d', { method: 'POST', body, headers: { Authorization: 'Bearer good' } });
  assert.equal(reply.status, 202);
  assert.equal((await reply.json()).id, 'task-1');
  assert.equal(seen.at(-1).url, '/openapi/v2/image-to-3d');
  assert.equal(seen.at(-1).body, body);
});

test('downloads the model without sending the key to the file host', async () => {
  const reply = await get('/api/tasks/task-1/model.glb');
  assert.equal(reply.status, 200);
  assert.deepEqual(Buffer.from(await reply.arrayBuffer()), model);
  assert.equal(seen.at(-1).url, '/file.glb?Signature=a%2Fb%2Bc~d&Expires=1');
  assert.equal(seen.at(-1).key, undefined);
});

test('passes on refusals and missing models', async () => {
  const refused = await get('/api/tasks/task-1', 'bad');
  assert.equal(refused.status, 401);
  assert.equal((await refused.json()).message, 'Invalid API key');
  assert.equal((await get('/api/tasks/none/model.glb')).status, 404);
});
