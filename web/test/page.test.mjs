// Opens Photo3D.html from disk, as a double-click does, against fake_space.py.
// Needs: pip install gradio, npm install, npx playwright install chromium. Then: npm test
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { statSync } from 'node:fs';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const { chromium } = createRequire(import.meta.url)('playwright');
const path = name => fileURLToPath(new URL(name, import.meta.url));
const photo = path('../../Sources/Assets.xcassets/AppIcon.appiconset/icon.png');
const good = 'hf_good00000000000000000000', usedUp = 'hf_usedUp00000000000000000000', tooLong = 'hf_tooLong0000000000000000000', wrong = 'hf_wrong00000000000000000000';
let space, browser;

before(async () => {
  space = spawn(process.env.PYTHON ?? 'python3', [path('fake_space.py')], { stdio: 'inherit', env: { ...process.env, SYSTEM: 'spaces', SPACE_ID: 'trellis-community/TRELLIS' } });
  for (let i = 0; i < 60; i++) {
    if (await fetch('http://localhost:7861/config').then(reply => reply.ok, () => false)) break;
    await new Promise(done => setTimeout(done, 500));
  }
  // Gradio treats localhost specially, so give the stand-in another name as hf.space has.
  browser = await chromium.launch({ args: ['--host-resolver-rules=MAP space.test 127.0.0.1', '--disable-features=LocalNetworkAccessChecks'] });
});
after(async () => { await browser?.close(); space.kill(); });

async function open(token, address = 'http://space.test:7861') {
  const page = await openPage(address);
  await page.fill('#token', token);
  await page.press('#token', 'Enter');
  await page.click('#make');
  return page;
}

async function openPage(address, saved) {
  const page = await (await browser.newContext()).newPage();
  page.on('pageerror', error => assert.fail(error));
  await page.addInitScript(saved => { if (saved) localStorage.huggingFaceToken = saved; }, saved);
  // Answer for huggingface.co, so the page finds the stand-in and signs its links as for a real account.
  await page.route('https://huggingface.co/**', route => {
    const { pathname } = new URL(route.request().url());
    const json = pathname.endsWith('/host') ? { subdomain: 'space', host: address } : pathname.endsWith('/jwt') ? { token: 'signed' } : {};
    route.fulfill({ status: route.request().headers().authorization === `Bearer ${wrong}` ? 401 : 200, json,
      headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization' } });
  });
  await page.goto('file://' + path('../Photo3D.html'));
  await page.setInputFiles('#file', photo);
  await page.click('#make'); // asks for the token first
  return page;
}

test('makes a model from a photo, shows it and downloads it', async () => {
  const page = await open(good);
  await page.waitForFunction(() => document.querySelector('model-viewer').loaded, null, { timeout: 30000 });
  const [download] = await Promise.all([page.waitForEvent('download'), page.click('#download')]);
  assert.equal(download.suggestedFilename(), 'photo3d.glb');
  assert.equal(statSync(await download.path()).size, statSync(path('../src/sample.glb')).size);
});

test('explains when the free time is used up', async () => {
  const page = await open(usedUp);
  await page.waitForSelector('.bad');
  const message = await page.textContent('#message');
  assert.match(message, /^Hugging Face has no free time for this right now\. .*Try again in 3:00:00$/);
});

test('explains when the service asks for more time than a free account has', async () => {
  const page = await open(tooLong);
  await page.waitForSelector('.bad');
  assert.match(await page.textContent('#message'), /^The service now asks for more computing time/);
});

test('accepts a token pasted with spaces and invisible characters', async () => {
  const page = await open(` ${good}\u200b\u00a0 `);
  await page.waitForSelector('#status:not([hidden]) #progress:not([hidden])');
  assert.equal(await page.evaluate(() => localStorage.huggingFaceToken), good);
});

test('asks again for a token shortened with dots, also when it was already saved', async () => {
  for (const short of ['hf_\u2026AbCd', 'hf_\u2022\u2022\u2022\u2022AbCd', 'hf_...AbCd']) {
    const page = await openPage('http://space.test:7861', short);
    await page.waitForSelector('#tokenProblem:visible');
    await page.press('#token', 'Enter');
    assert.ok(await page.isVisible('#tokenProblem'));
  }
});

test('explains when the token is wrong', async () => {
  const page = await open(wrong);
  await page.waitForSelector('.bad');
  assert.match(await page.textContent('#message'), /^Hugging Face rejected the token/);
});

test('explains when the service cannot be reached', async () => {
  const page = await open(good, 'http://space.test:1');
  await page.waitForSelector('.bad');
  assert.match(await page.textContent('#message'), /^Could not reach the service/);
});
