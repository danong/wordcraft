#!/usr/bin/env node

import { spawn } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';

const args = process.argv.slice(2);
const play = args.includes('--play');
const url = args.find((arg) => !arg.startsWith('--')) ?? 'http://127.0.0.1:8060/web/';
const chrome = process.env.CHROMIUM_PATH ?? `${process.env.HOME}/.cache/ms-playwright/chromium-1234/chrome-linux64/chrome`;

function fail(message) {
  console.error(`browser smoke failed: ${message}`);
  process.exitCode = 1;
}

async function waitForJson(endpoint, child, timeoutMs = 15000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (child.exitCode !== null) throw new Error(`Chromium exited (${child.exitCode})`);
    try {
      const response = await fetch(endpoint);
      if (response.ok) return await response.json();
    } catch {}
    await delay(100);
  }
  throw new Error(`timed out waiting for ${endpoint}`);
}

async function main() {
  const child = spawn(chrome, [
    '--headless=new', '--no-sandbox', '--disable-dev-shm-usage',
    '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    '--no-first-run', '--no-default-browser-check', '--remote-allow-origins=*',
    '--remote-debugging-port=0', `--user-data-dir=/tmp/wordcraft-chromium-profile-${process.pid}`, 'about:blank',
  ], { stdio: 'ignore' });
  let socket;
  try {
    const portFile = `/tmp/wordcraft-chromium-profile-${process.pid}/DevToolsActivePort`;
    let port;
    const portDeadline = Date.now() + 15000;
    while (Date.now() < portDeadline && !port) {
      if (child.exitCode !== null) throw new Error(`Chromium exited (${child.exitCode})`);
      try { port = (await readFile(portFile, 'utf8')).split('\n')[0]; } catch {}
      if (!port) await delay(100);
    }
    if (!port) throw new Error('timed out waiting for Chromium debugging port');
    const endpoint = `http://127.0.0.1:${port}`;
    const targets = await waitForJson(`${endpoint}/json`, child);
    const page = targets.find((target) => target.type === 'page');
    if (!page) throw new Error('Chromium did not expose a page target');
    socket = new WebSocket(page.webSocketDebuggerUrl);
    await new Promise((resolve, reject) => {
      socket.addEventListener('open', resolve, { once: true });
      socket.addEventListener('error', reject, { once: true });
    });
    let id = 0;
    const pending = new Map();
    const errors = [];
    let godotReady = false;
    const send = (method, params = {}) => new Promise((resolve, reject) => {
      const requestId = ++id;
      pending.set(requestId, { resolve, reject });
      socket.send(JSON.stringify({ id: requestId, method, params }));
    });
    socket.addEventListener('message', ({ data }) => {
      const message = JSON.parse(data);
      if (message.id && pending.has(message.id)) {
        const task = pending.get(message.id);
        pending.delete(message.id);
        message.error ? task.reject(new Error(message.error.message)) : task.resolve(message.result ?? {});
      }
      if (message.method === 'Runtime.exceptionThrown') {
        errors.push(message.params.exceptionDetails.text);
      }
      if (message.method === 'Runtime.consoleAPICalled' && message.params.type === 'error') {
        errors.push(message.params.args.map((arg) => arg.value ?? arg.description).join(' '));
      }
      if (message.method === 'Runtime.consoleAPICalled') {
        godotReady ||= message.params.args.some((arg) => String(arg.value ?? arg.description ?? '').includes('LEXICON_TD_READY'));
      }
    });
    await send('Page.enable');
    await send('Runtime.enable');
    await send('Page.navigate', { url });
    let canvas = false;
    for (let attempt = 0; attempt < 225; attempt++) {
      const result = await send('Runtime.evaluate', {
        expression: `({canvas: !!document.querySelector('canvas'), ready: document.readyState, title: document.title})`,
        returnByValue: true,
      });
      const state = result.result?.value;
      if (state?.canvas && godotReady) { canvas = true; break; }
      await delay(200);
    }
    if (!canvas) throw new Error(`Godot did not create a canvas and print LEXICON_TD_READY within 45 seconds (ready=${godotReady})`);
    if (play) console.log('--play is reserved for a later milestone');
    await delay(1000);
    if (errors.length) throw new Error(errors.join('\n'));
    console.log(`browser smoke passed: ${url} created a canvas without browser errors`);
  } finally {
    socket?.close();
    child.kill('SIGTERM');
  }
}

main().catch((error) => fail(error.message));
