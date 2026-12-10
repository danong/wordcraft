#!/usr/bin/env node

import { spawn } from 'node:child_process';
import { access, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { constants as fsConstants } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';

const args = process.argv.slice(2);
const play = args.includes('--play');
const combat = args.includes('--combat');
const corpus = args.includes('--corpus');
const upgrades = args.includes('--upgrades');
const screenshotPath = args.find((arg) => arg.startsWith('--screenshot='))?.slice('--screenshot='.length);
const viewportArg = args.find((arg) => arg.startsWith('--viewport='))?.slice('--viewport='.length);
const [width, height] = (viewportArg ?? '1120x810').split('x').map(Number);
const url = args.find((arg) => !arg.startsWith('--')) ?? 'http://127.0.0.1:8060/web/';
const projectRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..');

function fitsRack(word, rack) {
  const available = new Map();
  for (const letter of rack) available.set(letter, (available.get(letter) ?? 0) + 1);
  for (const letter of word) {
    const count = available.get(letter) ?? 0;
    if (!count) return false;
    available.set(letter, count - 1);
  }
  return true;
}

async function corpusCases() {
  const dataDir = process.env.WORDCRAFT_CORPUS_DIR ?? join(projectRoot, 'data');
  const baselinePath = process.env.WORDCRAFT_BASELINE_PATH ?? join(projectRoot, 'tools/semantic/baseline.json');
  const [catalog, dictionaryText, frozen] = await Promise.all([
    readFile(join(dataDir, 'words.json'), 'utf8').then(JSON.parse),
    readFile(join(dataDir, 'dictionary.txt'), 'utf8'),
    readFile(baselinePath, 'utf8').then(JSON.parse),
  ]);
  const rack = 'FIRESTONEI';
  const baselineWords = new Set(Object.keys(frozen.words ?? {}));
  const catalogWords = new Set(catalog.words.map((record) => record.word));
  const isNonstandard = (record) => record.effects.some((effect) => effect !== 'physical')
    || record.delivery !== 'projectile' || record.modifier !== '';
  const classified = catalog.words
    .filter((record) => record.source === 'esdb' && !baselineWords.has(record.word)
      && isNonstandard(record) && fitsRack(record.word, rack))
    .sort((a, b) => Number(b.effects.includes('slow')) - Number(a.effects.includes('slow'))
      || b.zipf - a.zipf || a.word.localeCompare(b.word))[0];
  const dictionaryOnly = dictionaryText.split(/\s+/)
    .filter((word) => /^[A-Z]{3,}$/.test(word) && !catalogWords.has(word)
      && !baselineWords.has(word) && fitsRack(word, rack))
    .sort((a, b) => Number(b.length === 4) - Number(a.length === 4)
      || a.length - b.length || a.localeCompare(b))[0];
  if (!classified) throw new Error('No newly classified, nonstandard catalog word fits opening rack FIRESTONEI');
  if (!dictionaryOnly) throw new Error('No dictionary-only word fits opening rack FIRESTONEI');
  return { classified: classified.word, dictionaryOnly };
}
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
  if ([play, combat, corpus, upgrades].filter(Boolean).length > 1) {
    throw new Error('choose one of --play, --combat, --corpus, or --upgrades');
  }
  const cases = corpus ? await corpusCases() : null;
  if (cases) console.log(`corpus cases: classified=${cases.classified}, dictionary-only=${cases.dictionaryOnly}`);
  const chrome = await findChromium();
  const profile = await mkdtemp(join(tmpdir(), 'lexicon-chromium-'));
  const child = spawn(chrome, [
    '--headless=new', '--no-sandbox', '--disable-dev-shm-usage',
    '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    `--window-size=${width},${height}`,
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
      const scale = Math.min(width / 1120, height / 810);
      x = x * scale + (width - 1120 * scale) / 2;
      y = y * scale + (height - 810 * scale) / 2;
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
      width, height, deviceScaleFactor: 1, mobile: false,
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
    if (corpus) {
      let logIndex = gameLogs.length;
      await typeText(cases.classified.toLowerCase());
      await click(553, 634);
      await waitForLog(`WORDCRAFT_PLACED ${cases.classified} CATALOG`, logIndex);

      logIndex = gameLogs.length;
      await click(948, 782);
      await waitForLog('WORDCRAFT_RESTARTED', logIndex);
      logIndex = gameLogs.length;
      await typeText(cases.dictionaryOnly.toLowerCase());
      await click(553, 634);
      await waitForLog(`WORDCRAFT_PLACED ${cases.dictionaryOnly} STANDARD`, logIndex);
      console.log(`corpus smoke passed: classified ${cases.classified}; dictionary-only ${cases.dictionaryOnly}`);
    } else if (upgrades) {
      let logIndex = gameLogs.length;
      await typeText('fit');
      await click(553, 634);
      await waitForLog('WORDCRAFT_PLACED FIT', logIndex);

      logIndex = gameLogs.length;
      await typeText('roe');
      await click(553, 634);
      await delay(250);
      if (gameLogs.slice(logIndex).some((line) => line.includes('WORDCRAFT_UPGRADED'))) {
        throw new Error('clicking the tower applied an upgrade before choosing a slot');
      }
      if (screenshotPath) await saveScreenshot();
      await click(857, 159);
      await waitForLog('WORDCRAFT_UPGRADED ROE SLOT 1 ADDED', logIndex);

      logIndex = gameLogs.length;
      await typeText('sin');
      await click(553, 634);
      await delay(250);
      if (gameLogs.slice(logIndex).some((line) => line.includes('WORDCRAFT_UPGRADED'))) {
        throw new Error('clicking the tower replaced an upgrade before choosing a slot');
      }
      await click(857, 159);
      await waitForLog('WORDCRAFT_UPGRADED SIN SLOT 1 REPLACED', logIndex);
      console.log('upgrade smoke passed: applied ROE to FIT and explicitly replaced it with SIN');
    } else if (play || combat) {
      await typeText('q');
      await click(46, 732); // Pull F with the mouse.
      await click(686, 696); // Shuffle the remaining tiles.
      await typeText('ire'); // Placement requires the F reserved before the shuffle.
      let logIndex = gameLogs.length;
      await click(553, 634);
      await waitForLog('WORDCRAFT_PLACED FIRE', logIndex);

      await typeText('sto');
      await pressKey('Escape', 27);
      await typeText('stonei');
      await pressKey('Backspace', 8);
      logIndex = gameLogs.length;
      await click(603, 634);
      await waitForLog('WORDCRAFT_PLACED STONE', logIndex);

      await click(932, 31);
      logIndex = gameLogs.length;
      await click(1040, 31);
      await waitForLog('WORDCRAFT_WAVE 1', logIndex);
      if (screenshotPath && !combat) {
        await delay(1000);
        await saveScreenshot();
      }
      await waitForLog('WORDCRAFT_CLEARED 1 RACK 10', logIndex, 30000);

      if (combat) {
        logIndex = gameLogs.length;
        await typeText('water');
        await click(103, 484);
        await waitForLog('WORDCRAFT_PLACED WATER CATALOG', logIndex);
        logIndex = gameLogs.length;
        await click(1040, 31);
        await waitForLog('WORDCRAFT_WAVE 2', logIndex);
        if (screenshotPath) {
          await delay(1400);
          await saveScreenshot();
        }
        await waitForLog('WORDCRAFT_CLEARED 2 RACK 10', logIndex, 30000);
        console.log('combat smoke passed: placed WATER and cleared wave 2');
      }

      logIndex = gameLogs.length;
      await click(948, 782);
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
