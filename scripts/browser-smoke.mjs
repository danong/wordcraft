#!/usr/bin/env node

import { spawn } from 'node:child_process';
import { access, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { constants as fsConstants } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const args = process.argv.slice(2);
const play = args.includes('--play');
const screenshotPath = args.find((arg) => arg.startsWith('--screenshot='))?.slice('--screenshot='.length);
const url = args.find((arg) => !arg.startsWith('--')) ?? 'http://127.0.0.1:8060/web/';
async function findChromium() {
  if (process.env.CHROMIUM_PATH) return process.env.CHROMIUM_PATH;
  for (const name of ['chromium', 'chromium-browser', 'google-chrome', 'google-chrome-stable', 'chrome']) {
    for (const directory of (process.env.PATH ?? '').split(delimiter)) {
      const candidate = join(directory, name);
      try { await access(candidate, fsConstants.X_OK); return candidate; } catch {}
    }
  }
  const cache = `${process.env.HOME}/.cache/ms-playwright`;
  try {
    const versions = (await readdir(cache)).filter((name) => /^chromium-\d+$/.test(name)).sort((a, b) =>
      Number(b.slice('chromium-'.length)) - Number(a.slice('chromium-'.length)));
    for (const version of versions) {
      const candidate = `${cache}/${version}/chrome-linux64/chrome`;
      try { await access(candidate, fsConstants.X_OK); return candidate; } catch {}
    }
  } catch {}
  throw new Error('Chromium not found; install it, put it on PATH, or set CHROMIUM_PATH');
}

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
  const chrome = await findChromium();
  const profile = await mkdtemp(join(tmpdir(), 'lexicon-chromium-'));
  const child = spawn(chrome, [
    '--headless=new', '--no-sandbox', '--disable-dev-shm-usage',
    '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    '--window-size=1120,810',
    '--no-first-run', '--no-default-browser-check', '--remote-allow-origins=*',
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
  ], { stdio: 'ignore' });
  let socket;
  let send;
  let screenshotCaptured = false;
  let saveScreenshot;
  try {
    const portFile = join(profile, 'DevToolsActivePort');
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
    const gameLogs = [];
    let godotReady = false;
    send = (method, params = {}) => new Promise((resolve, reject) => {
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
        const line = message.params.args.map((arg) => String(arg.value ?? arg.description ?? '')).join(' ');
        gameLogs.push(line);
        godotReady ||= line.includes('WORDCRAFT_READY');
      }
    });
    const evaluate = async (expression) => send('Runtime.evaluate', {
      expression, returnByValue: true, awaitPromise: true,
    });
    const click = async (x, y) => {
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
      await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
      await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
    };
    const typeText = async (text) => {
      for (const char of text) {
        const upper = char.toUpperCase();
        const keyCode = upper.codePointAt(0);
        const code = `Key${upper}`;
        const common = { key: char, code, windowsVirtualKeyCode: keyCode, nativeVirtualKeyCode: keyCode };
        await send('Input.dispatchKeyEvent', { type: 'keyDown', ...common });
        await send('Input.dispatchKeyEvent', { type: 'char', ...common, text: char, unmodifiedText: char });
        await send('Input.dispatchKeyEvent', { type: 'keyUp', ...common });
      }
    };
    const pressKey = async (key, windowsVirtualKeyCode) => {
      const event = { key, code: key, windowsVirtualKeyCode };
      await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...event });
      await send('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
    };
    const waitForLog = async (marker, startIndex, timeoutMs = 15000) => {
      const deadline = Date.now() + timeoutMs;
      while (Date.now() < deadline) {
        const match = gameLogs.slice(startIndex).find((line) => line.includes(marker));
        if (match) return match;
        if (errors.length) throw new Error(errors.join('\n'));
        await delay(50);
      }
      throw new Error(`timed out waiting for game log: ${marker}; observed logs: ${gameLogs.join(' | ') || '(none)'}`);
    };
    saveScreenshot = async () => {
      const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
      await writeFile(screenshotPath, Buffer.from(shot.data, 'base64'));
      screenshotCaptured = true;
      console.log(`screenshot saved: ${screenshotPath}`);
    };
    await send('Page.enable');
    await send('Runtime.enable');
    await send('Emulation.setDeviceMetricsOverride', {
      width: 1120, height: 810, deviceScaleFactor: 1, mobile: false,
    });
    await send('Page.navigate', { url });
    let canvas = false;
    let pageState;
    for (let attempt = 0; attempt < 225; attempt++) {
      const result = await evaluate(`({canvas: !!document.querySelector('canvas'), ready: document.readyState, title: document.title, crossOriginIsolated, viewport: [innerWidth, innerHeight], rect: (() => { const r = document.querySelector('canvas')?.getBoundingClientRect(); return r && [r.x, r.y, r.width, r.height]; })()})`);
      pageState = result.result?.value;
      if (pageState?.canvas && godotReady) { canvas = true; console.log(`canvas layout: ${JSON.stringify(pageState)}`); break; }
      await delay(200);
    }
    if (!canvas) throw new Error(`Godot did not create a canvas and print WORDCRAFT_READY within 45 seconds (ready=${godotReady})`);
    if (pageState.title !== 'wordcraft') throw new Error(`expected document title "wordcraft", got ${JSON.stringify(pageState.title)}`);
    console.log('document title is wordcraft');
    if (pageState.crossOriginIsolated !== false) throw new Error(`expected single-thread Web export without cross-origin isolation; crossOriginIsolated=${pageState.crossOriginIsolated}`);
    console.log('WebAssembly booted with crossOriginIsolated=false');
    if (play) {
      await typeText('q');
      await typeText('ffire');
      let logIndex = gameLogs.length;
      await click(561, 683);
      await waitForLog('WORDCRAFT_PLACED FIRE', logIndex);

      await typeText('sto');
      await pressKey('Escape', 27);
      await typeText('stonei');
      await pressKey('Backspace', 8);
      logIndex = gameLogs.length;
      await click(611, 683);
      await waitForLog('WORDCRAFT_PLACED STONE', logIndex);

      await click(870, 48);
      logIndex = gameLogs.length;
      await click(995, 48);
      await waitForLog('WORDCRAFT_WAVE 1', logIndex);
      if (screenshotPath) {
        await delay(1000);
        await saveScreenshot();
      }
      await waitForLog('WORDCRAFT_CLEARED 1 RACK 10', logIndex, 30000);

      logIndex = gameLogs.length;
      await click(995, 774);
      await waitForLog('WORDCRAFT_RESTARTED', logIndex);
      console.log('gameplay smoke passed: placed FIRE and STONE, cleared wave 1, replenished the rack, and restarted');
    }
    await delay(1000);
    if (errors.length) throw new Error(errors.join('\n'));
    console.log(`browser smoke passed: ${url} created a canvas without browser errors`);
  } finally {
    if (screenshotPath && !screenshotCaptured && socket?.readyState === WebSocket.OPEN) {
      try {
        await saveScreenshot();
      } catch (error) { console.error(`could not save screenshot: ${error.message}`); }
    }
    socket?.close();
    const exited = new Promise((resolve) => child.once('exit', resolve));
    if (child.exitCode === null && child.signalCode === null) {
      child.kill('SIGTERM');
      await Promise.race([exited, delay(2500)]);
    }
    await rm(profile, { recursive: true, force: true, maxRetries: 3 });
  }
}

main().catch((error) => fail(error.message));
