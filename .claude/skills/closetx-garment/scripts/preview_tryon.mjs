// Screenshot the real try-on page in 3D mode with test artwork. Needs internet (three.js CDN).
// Usage: see ../SKILL.md (args: model.glb outputDir [unpublished.glb])
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const [model, out, override] = process.argv.slice(2);
if (!model || !out) throw new Error('Usage: preview_tryon.mjs model.glb outputDir [unpublished.glb]');
const web = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../../../web');
const chromePath = process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
fs.mkdirSync(out, { recursive: true });

const artwork = (label) => `<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800">
<rect x="6" y="6" width="788" height="788" fill="none" stroke="#d33" stroke-width="12"/>
<circle cx="400" cy="400" r="250" fill="#2463eb"/>
<text x="400" y="440" font-size="120" text-anchor="middle" fill="#fff" font-family="Arial">${label}</text></svg>`;
const types = { '.html': 'text/html', '.js': 'text/javascript', '.glb': 'model/gltf-binary' };
const server = http.createServer((request, response) => {
  const name = decodeURIComponent(new URL(request.url, 'http://x').pathname);
  if (name === '/front.svg' || name === '/back.svg') {
    response.setHeader('content-type', 'image/svg+xml');
    return response.end(artwork(name === '/front.svg' ? 'FRONT' : 'BACK'));
  }
  const file = override && name === `/tryon/${model}` ? path.resolve(override) : path.join(web, name);
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) {
    response.statusCode = 404;
    return response.end();
  }
  response.setHeader('content-type', types[path.extname(file)] ?? 'application/octet-stream');
  response.end(fs.readFileSync(file));
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const site = `http://127.0.0.1:${server.address().port}`;

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'closetx-preview-'));
const chrome = spawn(chromePath, ['--headless=new', '--remote-debugging-port=0', '--use-angle=swiftshader',
  '--enable-unsafe-swiftshader', `--user-data-dir=${profile}`, '--no-first-run', 'about:blank']);
const problems = [];
try {
  const endpoint = await new Promise((resolve, reject) => {
    chrome.on('error', reject);
    chrome.on('exit', () => reject(new Error('Chrome closed early')));
    chrome.stderr.on('data', (data) => {
      const match = /ws:\/\/\S+/.exec(data);
      if (match) resolve(new URL(match[0]));
    });
  });
  const tab = await (await fetch(`http://${endpoint.host}/json/new?about:blank`, { method: 'PUT' })).json();
  const socket = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((resolve) => { socket.onopen = resolve; });
  const pending = new Map();
  let id = 0;
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    if (message.id) { pending.get(message.id)(message.result ?? {}); pending.delete(message.id); }
    if (message.method === 'Runtime.exceptionThrown') {
      problems.push(message.params.exceptionDetails.exception?.description ?? message.params.exceptionDetails.text);
    }
    // The page falls back to shirt.glb with only a console warning.
    if (message.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(message.params.type)) {
      const text = message.params.args.map((a) => a.value ?? a.description).join(' ');
      if (message.params.type === 'error' || text.includes('Could not load')) problems.push(text);
    }
  };
  const send = (method, params = {}) => new Promise((resolve) => {
    pending.set(++id, resolve);
    socket.send(JSON.stringify({ id, method, params }));
  });
  await send('Runtime.enable');
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 500, height: 600, deviceScaleFactor: 1, mobile: false });
  for (const [size, view] of [['S', 'front'], ['XL', 'front'], ['M', 'back']]) {
    const query = new URLSearchParams({
      mode: '3d', autoRotate: 'false', model, size, view, color: '#F4E3C8', front: '/front.svg', back: '/back.svg',
    });
    await send('Page.navigate', { url: `${site}/tryon/index.html?${query}` });
    await sleep(10000); // model, textures and the size/turn animation
    const status = await send('Runtime.evaluate', { expression: 'document.getElementById("status").textContent' });
    if (status.result?.value) problems.push(`${size} ${view}: page says "${status.result.value}"`);
    const shot = await send('Page.captureScreenshot', { format: 'png' });
    const file = path.join(out, `page_${size}_${view}.png`);
    fs.writeFileSync(file, Buffer.from(shot.data, 'base64'));
    console.log('SAVED', file);
  }
  socket.close();
} finally {
  chrome.removeAllListeners('exit');
  const closed = new Promise((resolve) => chrome.once('exit', resolve));
  chrome.kill();
  await Promise.race([closed, sleep(3000)]);
  server.close();
  try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }); } catch { /* temp folder */ }
}
for (const problem of problems) console.error('PROBLEM', problem);
process.exit(problems.length ? 1 : 0);
