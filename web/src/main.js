import { Client } from '@gradio/client';
import '@google/model-viewer';
import sample from './sample.glb';

// The public TRELLIS service. Its newer version, microsoft/TRELLIS.2, reserves 240 seconds a
// model. Hugging Face counts that as 360, and a free account only has 300 a day.
// This one reserves 120.
const space = 'trellis-community/TRELLIS';

const $ = id => document.getElementById(id);
let photo = null;       // the chosen photo, ready to send
let busy = false;
let unsaved = false;    // a new model is on screen and has not been downloaded
let modelLink = null;   // blob link of that model

function show(message, { working = false, bad = false } = {}) {
  $('viewer').hidden = $('tools').hidden = true;
  $('status').hidden = false;
  $('status').classList.toggle('bad', bad);
  $('message').textContent = message;
  $('progress').hidden = !working;
  $('sample').hidden = working;
}

function showModel(link, name) {
  if (modelLink) URL.revokeObjectURL(modelLink);
  modelLink = link.startsWith('blob:') ? link : null;
  unsaved = modelLink !== null;
  $('viewer').src = link;
  $('download').href = link;
  $('download').download = name;
  $('status').hidden = true;
  $('viewer').hidden = $('tools').hidden = false;
  resetView();
}

function resetView() {
  $('viewer').cameraOrbit = '25deg 70deg auto';
  $('viewer').cameraTarget = 'auto auto auto';
  $('viewer').fieldOfView = 'auto';
  $('viewer').jumpCameraToGoal();
}

function setBusy(value) {
  busy = value;
  $('make').disabled = busy || !photo;
}

async function choose(file) {
  if (!file || busy) return;
  try {
    const image = await createImageBitmap(file);
    const ratio = Math.min(1, 1536 / Math.max(image.width, image.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(image.width * ratio);
    canvas.height = Math.round(image.height * ratio);
    const pen = canvas.getContext('2d', { willReadFrequently: true });
    pen.drawImage(image, 0, 0, canvas.width, canvas.height);
    // The service uses a cut-out as it is, and removes the background of any other photo.
    const pixels = pen.getImageData(0, 0, canvas.width, canvas.height).data;
    const cutOut = pixels.some((value, i) => i % 4 === 3 && value < 255);
    const type = cutOut ? 'image/png' : 'image/jpeg';
    const data = await new Promise(done => canvas.toBlob(done, type, 0.92));
    photo = new File([data], cutOut ? 'photo.png' : 'photo.jpg', { type });
  } catch {
    show('That file could not be opened. Use a JPG, PNG or WebP photo. iPhone HEIC photos need saving as JPG first.', { bad: true });
    return;
  }
  URL.revokeObjectURL($('preview').src);
  $('preview').src = URL.createObjectURL(photo);
  $('preview').hidden = false;
  $('dropText').hidden = true;
  setBusy(false);
}

// Fills in the settings the service publishes, so new ones there don't break this page.
async function settings(client, image) {
  const { parameters } = (await client.view_api()).named_endpoints['/generate_and_extract_glb'];
  return parameters.map(({ component, label, parameter_default }) => {
    if (component === 'Image') return image;
    if (label === 'Seed') return Math.floor(Math.random() * 2 ** 31);
    return parameter_default;
  });
}

async function make() {
  const token = readToken(localStorage.huggingFaceToken ?? '');
  if (!token) { openSettings(); return; }
  if (unsaved && !confirm('Make a new model without downloading this one?')) return;
  setBusy(true);
  try {
    show('Connecting to Hugging Face…', { working: true });
    await checkToken(token);
    const client = await Client.connect(space, { token, events: ['status', 'data'] });
    await client.predict('/start_session');
    show('Cutting the item out of the photo…', { working: true });
    const image = (await client.predict('/preprocess_image', [photo])).data[0];
    const file = await generate(client, await settings(client, image));
    show('Downloading the model…', { working: true });
    const reply = await fetch(file.url);
    if (!reply.ok) throw new Error('The finished model could not be downloaded.');
    showModel(URL.createObjectURL(await reply.blob()), 'photo3d.glb');
  } catch (error) {
    show(explain(error), { bad: true });
  } finally {
    setBusy(false);
  }
}

// Finds the token in pasted text, which can hold spaces or invisible characters.
// A token copied from Hugging Face's list is shortened with dots, so it doesn't match.
function readToken(text) {
  return text.replace(/[^\x21-\x7e]/g, '').match(/hf_\w{20,}/)?.[0];
}

// The service treats a wrong token as a guest, and guests don't get enough free time.
async function checkToken(token) {
  const reply = await fetch('https://huggingface.co/api/whoami-v2', { headers: { Authorization: `Bearer ${token}` } });
  if (reply.status === 401) throw new Error('Hugging Face rejected the token. Check it under "Hugging Face token".');
}

async function generate(client, values) {
  for await (const event of client.submit('/generate_and_extract_glb', values)) {
    // Look at the path, because the link has a signature after the file name.
    const model = event.type === 'data' && event.data.find(item => item?.path?.endsWith('.glb'));
    if (model) return model;
    if (event.type !== 'status') continue;
    if (event.stage === 'error') throw event;
    show(event.stage === 'pending' && event.position > 0
      ? `Waiting in the queue, ${event.position} ahead of you…`
      : 'Building the 3D model. This can take a few minutes, so keep this page open.', { working: true });
  }
  throw new Error('The service finished without returning a model. Try again later.');
}

function explain(error) {
  // Service messages can contain HTML.
  const detail = new DOMParser().parseFromString(String(error?.message ?? error ?? ''), 'text/html').body.textContent.trim();
  if (/larger than the maximum/i.test(detail)) return 'The service now asks for more computing time than a free Hugging Face account allows.';
  if (/quota/i.test(detail)) return `Hugging Face has no free time for this right now. ${detail}`;
  if (/failed to fetch|could not be loaded|could not resolve/i.test(detail)) return 'Could not reach the service on Hugging Face. Check your connection, or try again later.';
  return detail || 'The service could not make this model. Try again later.';
}

function openSettings() {
  $('token').value = localStorage.huggingFaceToken ?? '';
  checkEntry();
  $('settings').showModal();
}

// Shows whether the box holds a full token. An empty box is fine and clears the saved one.
function checkEntry() {
  const entry = $('token').value.trim();
  const valid = !entry || Boolean(readToken(entry));
  $('tokenProblem').hidden = valid;
  return valid;
}

$('file').onchange = event => { choose(event.target.files[0]); event.target.value = ''; };
$('drop').ondragover = event => { event.preventDefault(); $('drop').classList.add('over'); };
$('drop').ondragleave = () => $('drop').classList.remove('over');
$('drop').ondrop = event => { event.preventDefault(); $('drop').classList.remove('over'); choose(event.dataTransfer.files[0]); };
$('make').onclick = make;
$('sample').onclick = () => showModel(sample, 'sample.glb');
$('download').onclick = () => { unsaved = false; };
$('reset').onclick = resetView;
$('openSettings').onclick = openSettings;
$('cancel').onclick = () => $('settings').close();
$('tokenForm').onsubmit = event => {
  if (!checkEntry()) { event.preventDefault(); return; }
  localStorage.huggingFaceToken = readToken($('token').value) ?? '';
};
$('settings').onclose = () => { $('token').value = ''; };
// The service deletes a model soon after it is made, so closing the page can lose it.
window.onbeforeunload = event => { if (busy || unsaved) event.preventDefault(); };
