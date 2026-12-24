#!/usr/bin/env node

import { once } from 'node:events';
import { spawn } from 'node:child_process';
import { access, mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { constants as fsConstants } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, dirname, join } from 'node:path';
import { parseArgs } from 'node:util';
import { setTimeout as delay } from 'node:timers/promises';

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

async function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      scenario: { type: 'string', default: 'boot' },
      viewport: { type: 'string', default: '1120x810' },
      screenshot: { type: 'string' },
    },
  });
  const { scenario, viewport, screenshot: screenshotPath } = values;
  if (!['boot', 'play', 'upgrades', 'touch', 'tutorial', 'library'].includes(scenario)) {
    throw new Error('choose --scenario=boot, play, upgrades, touch, tutorial, or library');
  }
  if (!/^[1-9]\d*x[1-9]\d*$/.test(viewport) || positionals.length > 1) {
    throw new Error('usage: browser-smoke.mjs [url] [--scenario=boot|play|upgrades|touch|tutorial|library] [--viewport=WIDTHxHEIGHT] [--screenshot=path.png]');
  }
  const [width, height] = viewport.split('x').map(Number);
  const [url = 'http://127.0.0.1:8060/web/'] = positionals;
  const chrome = await findChromium();
  const profile = await mkdtemp(join(tmpdir(), 'wordcraft-chromium-'));
  const child = spawn(chrome, [
    '--headless=new', '--no-sandbox', '--disable-dev-shm-usage',
    '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    '--no-first-run', '--no-default-browser-check', '--remote-allow-origins=*',
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe'] });
  let stderr = '';
  child.stderr.setEncoding('utf8').on('data', (chunk) => {
    stderr = (stderr + chunk).slice(-4000);
  });
  const stop = () => child.kill('SIGTERM');
  process.once('SIGTERM', stop);
  process.once('SIGINT', stop);
  const closed = new Promise((resolve) => child.once('close', resolve));
  let socket;
  const gameLogs = [];
  try {
    await once(child, 'spawn');
    const portFile = join(profile, 'DevToolsActivePort');
    let port;
    const portDeadline = Date.now() + 15000;
    while (Date.now() < portDeadline && !port) {
      if (child.exitCode !== null || child.signalCode) throw new Error('Chromium exited before opening its debugging socket');
      if (/bind\(\) failed: (Operation not permitted|Permission denied)/i.test(stderr)) {
        throw new Error('Chromium cannot open its debugging socket. Run with loopback socket access.');
      }
      try { port = (await readFile(portFile, 'utf8')).split('\n')[0]; } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
      if (!port) await delay(100);
    }
    if (!port) throw new Error('timed out waiting for Chromium debugging port');
    const response = await fetch(`http://127.0.0.1:${port}/json`, { signal: AbortSignal.timeout(5000) });
    const targets = await response.json();
    const page = targets.find((target) => target.type === 'page');
    if (!page) throw new Error('Chromium did not expose a page target');
    socket = new WebSocket(page.webSocketDebuggerUrl);
    await once(socket, 'open', { signal: AbortSignal.timeout(5000) });
    let id = 0;
    const pending = new Map();
    const errors = [];
    const send = (method, params = {}) => new Promise((resolve, reject) => {
      if (socket.readyState !== WebSocket.OPEN) {
        reject(new Error('Chromium debugging connection closed'));
        return;
      }
      const requestId = ++id;
      const timer = setTimeout(() => {
        pending.delete(requestId);
        reject(new Error(`Chromium did not respond to ${method}`));
      }, 10000);
      pending.set(requestId, { resolve, reject, timer });
      socket.send(JSON.stringify({ id: requestId, method, params }));
    });
    socket.addEventListener('close', () => {
      for (const { reject, timer } of pending.values()) {
        clearTimeout(timer);
        reject(new Error('Chromium debugging connection closed'));
      }
      pending.clear();
    });
    socket.addEventListener('message', ({ data }) => {
      const message = JSON.parse(data);
      if (message.id && pending.has(message.id)) {
        const task = pending.get(message.id);
        pending.delete(message.id);
        clearTimeout(task.timer);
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
      }
    });
    const evaluate = async (expression) => send('Runtime.evaluate', {
      expression, returnByValue: true, awaitPromise: true,
    });
    const nextFrame = () => evaluate('new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))');
    const scale = Math.min(width / 1120, height / 810);
    // The map and dialogs stay centered. The header and tray anchor to opposite edges.
    const extraHeight = (height / scale - 810) / 2;
    const gamePoint = (x, y) => {
      return { x: x * scale + (width - 1120 * scale) / 2, y: y * scale + (height - 810 * scale) / 2 };
    };
    const move = (x, y) => send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...gamePoint(x, y) });
    const click = async (x, y) => {
      const point = gamePoint(x, y);
      await move(x, y);
      await send('Input.dispatchMouseEvent', { type: 'mousePressed', ...point, button: 'left', clickCount: 1 });
      await send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point, button: 'left', clickCount: 1 });
    };
    const capture = async (name) => {
      if (!screenshotPath) return;
      await nextFrame();
      const frame = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
      const path = join(dirname(screenshotPath), name);
      await mkdir(dirname(path), { recursive: true });
      await writeFile(path, Buffer.from(frame.data, 'base64'));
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
    const pressKey = async (key, windowsVirtualKeyCode, modifiers = 0) => {
      const event = { key, code: key, windowsVirtualKeyCode, modifiers };
      await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...event });
      await send('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
    };
    const waitForLogAny = async (markers, startIndex, timeoutMs = 5000) => {
      const deadline = Date.now() + timeoutMs;
      while (Date.now() < deadline) {
        if (errors.length) throw new Error(errors.join('\n'));
        if (socket.readyState !== WebSocket.OPEN) throw new Error('Chromium debugging connection closed');
        if (gameLogs.slice(startIndex).some((line) => markers.some((marker) => line.includes(marker)))) return;
        await delay(50);
      }
      throw new Error(`timed out waiting for ${markers.join(" or ")}`);
    };
    const waitForLog = (marker, index, timeout) => waitForLogAny([marker], index, timeout);
    // Inspect the committed IDBFS files so reload waits for durable writes.
    const durableRecord = async (name, predicate) => {
      const deadline = Date.now() + 8000;
      while (Date.now() < deadline) {
        const { result } = await evaluate(`new Promise((resolve, reject) => {
          const open = indexedDB.open('/userfs');
          open.onerror = () => reject(open.error);
          open.onsuccess = () => {
            const db = open.result;
            const store = db.transaction('FILE_DATA').objectStore('FILE_DATA');
            const request = store.openCursor();
            request.onerror = () => { db.close(); reject(request.error); };
            request.onsuccess = () => {
              const cursor = request.result;
              if (cursor && !cursor.key.endsWith(${JSON.stringify(name === 'settings' ? '/records/' : '/records-v9/')} + ${JSON.stringify(name)} + '.json')) {
                cursor.continue();
                return;
              }
              db.close();
              resolve(cursor ? JSON.parse(new TextDecoder().decode(cursor.value.contents)).data : null);
            };
          };
        })`);
        if (result?.value && predicate(result.value)) return result.value;
        if (errors.length) throw new Error(errors.join('\n'));
        await delay(50);
      }
      throw new Error(`IndexedDB did not commit the expected ${name} record`);
    };
    const reload = async () => {
      const index = gameLogs.length;
      await send('Page.reload');
      await waitForLog('WORDCRAFT_MENU', index, 45000);
    };
    await send('Page.enable');
    await send('Runtime.enable');
    const phone = scenario === 'touch' || (['tutorial', 'library'].includes(scenario) && Math.min(width, height) < 600);
    await send('Emulation.setDeviceMetricsOverride', {
      width, height, deviceScaleFactor: 1, mobile: phone,
    });
    if (phone) await send('Emulation.setTouchEmulationEnabled', { enabled: true });
    await send('Page.navigate', { url });
    await waitForLog('WORDCRAFT_MENU', 0, 45000);
    const { result } = await evaluate(`(() => {
      const canvas = document.querySelector('canvas');
      return { title: document.title, crossOriginIsolated, size: [canvas?.width, canvas?.height] };
    })()`);
    const pageState = result?.value;
    if (pageState?.title !== 'wordcraft' || pageState.crossOriginIsolated !== false ||
        !pageState.size.every((dimension) => dimension > 0)) {
      throw new Error(`unexpected page or canvas state: ${JSON.stringify(pageState)}`);
    }

    await capture('typing.png');
    await delay(1150);
    await capture('welcome.png');
    if (scenario !== 'tutorial') {
      await pressKey('Tab', 9);
      await pressKey('Enter', 13);
      await durableRecord('profile', data => data.tutorial_choice === 'skip');
    }
    await capture('main-menu.png');
    if (screenshotPath && scenario !== 'touch') {
      await move(515, 439);
      await delay(220);
      await capture('chapter-hover.png');
      await move(20, 20);
    }
    const tab = async count => {
      for (let index = 0; index < count; index++) await pressKey('Tab', 9);
    };
    const openArchives = async () => {
      await tab(4);
      await pressKey('Enter', 13);
    };
    const openCollection = async () => {
      await pressKey('Tab', 9, 8); // Collection precedes Back in the focus cycle.
      await pressKey('Enter', 13);
    };
    const reviewProfile = async (words, campaigns, label) => {
      await openArchives();
      const dictionary = gameLogs.length;
      await openCollection();
      await waitForLog(`WORDCRAFT_DICTIONARY ${words}`, dictionary);
      await capture(`dictionary-${label}.png`);
      await click(560, 134 - Math.min(extraHeight, 45));
      await capture(`mastery-${label}.png`);
      await click(676, 134 - Math.min(extraHeight, 45));
      await capture(`passives-${label}.png`);
      await pressKey('Escape', 27);
      await pressKey('Escape', 27);
      const statistics = gameLogs.length;
      await pressKey('Tab', 9, 8);
      await nextFrame();
      await pressKey('Enter', 13);
      await waitForLog(`WORDCRAFT_STATISTICS ${campaigns}`, statistics);
      await capture(`statistics-${label}.png`);
      await pressKey('Escape', 27);
    };
    const editWord = async (index) => {
      await waitForLog('WORDCRAFT_SEED_SELECTION', index);
      await nextFrame();
      for (let tab = 0; tab < 4; tab++) await pressKey('Tab', 9);
      await nextFrame();
    };
    // Add a recorded win to unlock longer seeds in the disposable browser profile.
    const advanceProfile = async () => {
      await durableRecord('profile', (data) => data.passive === 'Shorthand');
      const written = await evaluate(`new Promise((resolve, reject) => {
        const open = indexedDB.open('/userfs');
        open.onsuccess = () => {
          const db = open.result;
          const tx = db.transaction('FILE_DATA', 'readwrite');
          const request = tx.objectStore('FILE_DATA').openCursor();
          tx.oncomplete = () => { db.close(); resolve(true); };
          tx.onerror = () => reject(tx.error);
          request.onsuccess = () => {
            const cursor = request.result;
            if (!cursor) return reject(Error('profile missing'));
            if (!cursor.key.endsWith('/records-v9/profile.json')) return cursor.continue();
            const entry = cursor.value;
            const record = JSON.parse(new TextDecoder().decode(entry.contents));
            record.data.campaigns['a'.repeat(64)] = {
              seed: 'ADVENTURE', length: 9, score: 13, result: 'won', cleared: 9,
              core: 5, initial: 10, towers: 8, at: 100, daily: {}
            };
            entry.contents = new TextEncoder().encode(JSON.stringify(record));
            entry.timestamp = new Date();
            cursor.update(entry);
          };
        };
      })`);
      if (!written.result?.value) throw new Error('Could not prepare advanced profile');
      await reload();
      await delay(1100);
      await capture('advanced-menu.png');
      await pressKey('Tab', 9, 8);
    };
    if (scenario === 'library') {
      for (let room = 0; room < 3; room++) {
        if (phone) {
          const roomCenters = [0.16, 0.5, 0.84];
          const point = { x: width * roomCenters[room], y: height * 0.52 };
          await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [point] });
          await nextFrame();
          await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        } else {
          const x = [125, 560, 995][room];
          await move(x, 422);
          await capture(`library-hover-${room}.png`);
          await click(x, 422);
        }
        await nextFrame();
        await tab(1);
        await pressKey('Enter', 13);
        const expected = ['rack', 'damage', 'burn'][room];
        await durableRecord('profile', data => data.library?.[String(room * 3)] === expected);
        await capture(`library-room-${room}.png`);
        await pressKey('Escape', 27);
      }
      await reload();
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_SEED_SELECTION', 0);
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_READY', 0);
      const started = await durableRecord('campaign', data => data.build.capacity === 11 && data.build.library?.['6'] === 'burn');
      if (started.build.library?.['3'] !== 'damage') throw new Error('Workshop upgrade was not frozen');
      await capture('library-campaign.png');
      const restart = gameLogs.length;
      await reload();
      await capture('library-continue.png');
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_RESTORED', restart);
      if (phone) {
        const unit = height > width ? width / 560 : height / 630;
        const point = { x: width - 130 * unit, y: 44 * unit };
        await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [point] });
        await nextFrame();
        await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      } else {
        await click(984, 31 - extraHeight);
      }
      await waitForLog('WORDCRAFT_WAVE 1', restart);
      await capture('library-wave.png');
      if (errors.length) throw new Error(errors.join('\n'));
      console.log('Library campaign passed', viewport);
      return;
    }
    if (scenario === 'tutorial') {
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_SEED_SELECTION', 0);
      await capture('tutorial-setup.png');
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_READY HEY', 0);
      await durableRecord('campaign', data => data.build.mode === 'tutorial');
      await capture('tutorial-construction.png');
    } else if (scenario === 'touch') {
      const tap = async (x, y) => {
        await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
        await nextFrame();
        await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        await delay(200);
      };
      await capture('title.png');
      const portrait = height > width;
      const unit = portrait ? width / 560 : height / 630;
      const center = (offset) => tap(width / 2, height / 2 + offset * unit);
      await tap(width / 2, height * (portrait ? 0.775 : 0.93));
      await capture('setup.png');
      await center(110);
      await waitForLog('WORDCRAFT_READY', 0);
      await capture('rack.png');
      // Read the randomized rack and routes from the durable checkpoint.
      // All commands still go through browser touch events.
      const words = (await readFile('data/dictionary.txt', 'utf8')).split(/\s+/).filter(word => word.length === 3);
      const build = async wave => {
        const { build: { rack, level, towers, opening } } = await durableRecord('campaign',
          data => data.build.combat.wave === wave);
        const indices = [];
        const spell = word => {
          indices.length = 0;
          for (const letter of word) {
            const i = [...rack].findIndex((tile, index) => tile === letter && !indices.includes(index));
            if (i < 0) return false;
            indices.push(i);
          }
          return true;
        };
        if (wave === 0 ? !spell(opening) : !words.some(spell)) return;
        for (const i of indices) {
          await tap((portrait ? width - 480 * unit : width - 475 * unit) + (i % 5) * 97 * unit,
            (portrait ? height - 265 * unit : height / 2 + 9 * unit) + Math.floor(i / 5) * 63 * unit);
        }
        await capture('draft.png');
        const [cols, rows] = level.size;
        const roads = level.routes.flat();
        const occupied = new Set([...roads, ...towers.map(t => t.cell),
          ...level.terrain.filter(([, type]) => type === 3).map(([cell]) => cell)].map(String));
        const cells = Array.from({ length: cols * rows }, (_, i) => [i % cols, Math.floor(i / cols)]);
        const coverage = ([x, y]) => roads.filter(([a, b]) => Math.hypot(x - a, y - b) <= 2.4).length;
        const [x, y] = cells.filter(cell => !occupied.has(String(cell))).sort((a, b) => coverage(b) - coverage(a))[0];
        const boardX = portrait ? width / 2 - 8 * unit : (width - 536 * unit) / 2;
        const boardY = portrait ? height / 2 - 203 * unit : height / 2 + 35 * unit;
        const step = Math.min((portrait ? 508 : width / unit - 556) / cols,
          (portrait ? height / unit - 605 : 498) / (rows * 0.8)) * unit;
        const from = gameLogs.length;
        const point = ([col, row]) => ({
          x: boardX + (col + 0.5 - cols / 2) * step,
          y: boardY + (row + 0.5 - rows / 2) * step * 0.8,
        });
        const touch = async (type, ...touchPoints) => {
          await send('Input.dispatchTouchEvent', { type, touchPoints });
          await nextFrame();
        };
        const destination = point([x, y]);
        if (wave === 0) {
          const pair = radius => [-1, 1].map((sign, id) => ({ id, x: boardX + sign * radius, y: boardY }));
          await touch('touchStart', ...pair(35));
          await touch('touchMove', ...pair(70));
          await capture('zoom.png');
          await touch('touchEnd');
          await delay(180);
          await touch('touchStart', ...pair(90));
          await touch('touchMove', ...pair(20));
          await delay(180);
          await touch('touchEnd');
          const start = point(cells.find(cell => !occupied.has(String(cell)) && String(cell) !== String([x, y])));
          await tap(start.x, start.y);
          await touch('touchStart', start);
          await touch('touchMove', destination);
          await delay(150);
          await touch('touchEnd');
        } else {
          await tap(destination.x, destination.y);
        }
        await capture('preview.png');
        if (gameLogs.slice(from).some(line => line.includes('WORDCRAFT_PLACED'))) throw new Error('Premature placement');
        await tap(width - 185 * unit, portrait ? height - 463 * unit : 105 * unit);
        await capture('built.png');
        await waitForLog('WORDCRAFT_PLACED', from, 1500);
        await tap(portrait ? 50 * unit : width - 472 * unit, portrait ? height - 463 * unit : 105 * unit);
      };
      await build(0);
      await tap(width - 235 * unit, 44 * unit);
      const completion = gameLogs.length;
      for (let wave = 1; wave <= 3; wave++) {
        const from = gameLogs.length;
        if (wave > 1) await build(wave - 1);
        await tap(width - 130 * unit, 44 * unit);
        await waitForLog('WORDCRAFT_WAVE ' + wave, from, 3000);
        await waitForLogAny(['WORDCRAFT_CLEARED', 'WORDCRAFT_COMPLETION'], from, 90000);
        if (gameLogs.slice(completion).some(line => line.includes('WORDCRAFT_COMPLETION'))) break;
      }
      await waitForLog('WORDCRAFT_COMPLETION', completion);
      await delay(700);
      await capture('completion.png');
      await durableRecord('profile', data => Object.keys(data.campaigns).length === 1);
      if (errors.length) throw new Error(errors.join('\n'));
      const outcome = gameLogs.find(line => line.includes('WORDCRAFT_COMPLETION'));
      await reload();
      await delay(1100);
      await openArchives();
      await openCollection();
      await waitForLog('WORDCRAFT_DICTIONARY', completion, 3000);
      await capture('collection.png');
      if (errors.length) throw new Error(errors.join('\n'));
      console.log('Touch campaign passed', viewport, outcome);
      return;
    }
    let finalShot;
    if (scenario !== 'boot' && scenario !== 'tutorial') {
      await pressKey('Tab', 9);
      await pressKey('Enter', 13);
      await nextFrame();
      await capture('daily.png');
      const dailyExit = gameLogs.length;
      await pressKey('Escape', 27);
      await waitForLog('WORDCRAFT_MENU', dailyExit);
      await reviewProfile(0, 0, 'empty');
      const seedIndex = gameLogs.length;
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_SEED_SELECTION', seedIndex);
      await capture('first-setup.png');
      await editWord(seedIndex);
      await typeText('zzz');
      await pressKey('Enter', 13);
      await nextFrame();
      if (gameLogs.some((line) => line.includes('WORDCRAFT_READY'))) {
        throw new Error('an invalid seed started a run');
      }
      const retryIndex = gameLogs.length;
      await pressKey('Escape', 27);
      await pressKey('Enter', 13);

      await waitForLog('WORDCRAFT_SEED_SELECTION', retryIndex);
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_READY', retryIndex);
      await durableRecord('campaign', data => data.build.level.seed_word.length === 3);
      await capture('first-board.png');
      await advanceProfile();
      const advanced = gameLogs.length;
      await pressKey('Enter', 13);
      await editWord(advanced);
      await typeText('firestorms');
      await nextFrame();
      await capture('campaign-start.png');
      const beginIndex = gameLogs.length;
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_READY FIRESTORMS', beginIndex);
      await capture('campaign-board.png');

      // Fit the map across the battlefield independently of the floating card.
      const mapWidth = width / scale - 56;
      const cell = Math.min(mapWidth / 16, (540 + 2 * extraHeight) / (12 * 0.8));
      const firstX = 560 - 8 * cell;
      const mapCell = (x, y) => [firstX + (x + 0.5) * cell, 350 + (y - 5.5) * cell * 0.8];
      const enhanced = mapCell(11, 1); // FIRESTORMS places a reach tile at (11, 1).
      const placeIndex = gameLogs.length;
      await move(200, 100);
      await typeText('fire');
      await capture('campaign-composition.png');
      await move(...enhanced);
      await capture('campaign-placement.png');
      await click(...enhanced);
      await waitForLog('WORDCRAFT_PLACED FIRE', placeIndex);

      const publishDraft = async () => {
        const enter = { key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 };
        await send('Input.dispatchKeyEvent', { ...enter, type: 'rawKeyDown', modifiers: 2 });
        await send('Input.dispatchKeyEvent', { ...enter, type: 'keyUp' });
      };
      const publishIndex = gameLogs.length;
      await typeText('storm');
      await capture('campaign-publish-preview.png');
      if (screenshotPath) {
        await move(820, 235);
        await nextFrame();
        await move(840, 231);
        await delay(1000);
        await capture('campaign-stat-tooltip.png');
      }
      await click(375, 695 + extraHeight); // Sell STORM
      await waitForLog('WORDCRAFT_PUBLISHED STORM', publishIndex);
      await capture('campaign-published.png');
      await nextFrame();
      finalShot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });

      await pressKey('Escape', 27); // Clear tower selection.
      const pauseIndex = gameLogs.length;
      await pressKey('Escape', 27);
      await waitForLog('WORDCRAFT_PAUSED', pauseIndex);
      await capture('pause-menu.png');
      await pressKey('Tab', 9);
      await pressKey('Enter', 13);
      await capture('settings.png');
      await pressKey('Enter', 13);
      await pressKey('ArrowDown', 40);
      await pressKey('Enter', 13);
      await durableRecord('settings', (data) => data.speed === 1);
      await pressKey('Escape', 27);
      const menuIndex = gameLogs.length;
      for (let tab = 0; tab < 3; tab++) await pressKey('Tab', 9);
      await nextFrame();
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_MENU', menuIndex);
      const continueIndex = gameLogs.length;
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_RESUMED', continueIndex);

      const checkpoint = await durableRecord('campaign', (data) =>
        data.build.level.seed_word === 'FIRESTORMS' && data.build.published && data.build.ink === 7 && data.build.rack === 'S');
      const restoredMarker = `WORDCRAFT_RESTORED WAVE 0 TOWERS 1 RACK ${checkpoint.build.rack} INK ${checkpoint.build.ink}`;
      await reload();
      const settingsIndex = gameLogs.length;
      await tab(2);
      await pressKey('Enter', 13);
      await waitForLog('WORDCRAFT_SETTINGS 1', settingsIndex);
      await pressKey('Escape', 27);
      const restoredIndex = gameLogs.length;
      await pressKey('Enter', 13);
      await waitForLog(restoredMarker, restoredIndex);

      if (scenario === 'play') {
        const waveIndex = gameLogs.length;
        await click(984, 31 - extraHeight);
        await waitForLog('WORDCRAFT_WAVE 1', waveIndex);
        await delay(1200); // Let the first enemies spawn before hiding and reloading the page.
        await capture('combat-double.png');
        const hiddenIndex = gameLogs.length;
        const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
        await send('Target.activateTarget', { targetId });
        const hidden = await evaluate(`new Promise(resolve => {
          if (document.hidden) return resolve(true);
          document.addEventListener("visibilitychange", () => resolve(document.hidden), { once: true });
          setTimeout(() => resolve(false), 3000);
        })`);
        if (hidden.result?.value !== true) throw new Error('switching tabs did not hide the gameplay page');
        await send('Target.closeTarget', { targetId });
        await send('Page.bringToFront');
        await nextFrame();
        const visible = await evaluate('!document.hidden');
        if (visible.result?.value !== true) throw new Error('gameplay page did not become visible again');
        if (gameLogs.slice(hiddenIndex).some((line) => line.includes('WORDCRAFT_PAUSED'))) {
          throw new Error('tab switch unexpectedly paused combat');
        }
        await reload();
        const rewindIndex = gameLogs.length;
        await pressKey('Enter', 13);
        await waitForLog(restoredMarker, rewindIndex);
        const preWave = await durableRecord('campaign', (data) => data.build.combat.wave === 0);
        if (JSON.stringify(checkpoint) !== JSON.stringify(preWave)) {
          throw new Error('combat changed the pre-wave checkpoint');
        }
        const restartedWave = gameLogs.length;
        await click(984, 31 - extraHeight);
        await waitForLog('WORDCRAFT_WAVE 1', restartedWave);
      }

      await reload();
      const replacementIndex = gameLogs.length;
      // Continue is focused on startup. Move backward to New Run.
      await pressKey('Tab', 9, 8);
      await pressKey('Enter', 13);
      await editWord(replacementIndex);
      const replacementSeed = scenario === 'upgrades' ? 'AFTERIMAGE' : 'STONE';
      await typeText(replacementSeed.toLowerCase());
      await nextFrame();
      await capture('replacement.png');
      await pressKey('Enter', 13);
      await waitForLog(`WORDCRAFT_READY ${replacementSeed}`, replacementIndex);
      await durableRecord('campaign', (data) => data.build.buff && data.build.level.seed_word === replacementSeed && data.build.towers.length === 0);
      await durableRecord('settings', (data) => data.speed === 1);
      await reload();
      const replacementRestore = gameLogs.length;
      await pressKey('Enter', 13);
      await waitForLog(`WORDCRAFT_READY ${replacementSeed}`, replacementRestore);
      if (scenario === 'upgrades') {
        // AFTERIMAGE opens with AGE, FIRE and TAM. The first three cells can form AFT.
        const age = mapCell(0, 0);
        const fire = mapCell(1, 0);
        const tam = mapCell(2, 0);
        await typeText('fire');
        await move(...fire);
        await capture('campaign-known-placement.png');
        await pressKey('Escape', 27);
        let index = gameLogs.length;
        await typeText('age');
        await click(...age);
        await waitForLog('WORDCRAFT_PLACED AGE', index);
        index = gameLogs.length;
        await typeText('tam');
        await click(...tam);
        await waitForLog('WORDCRAFT_PLACED TAM', index);
        await typeText('fire');
        await move(...fire);
        await capture('campaign-unknown-board-word.png');
        await durableRecord('profile', (data) => data.words.FIRE?.tower && !data.words.STORM?.tower);
        index = gameLogs.length;
        await click(...fire);
        await waitForLog('WORDCRAFT_PLACED FIRE', index);
        await durableRecord('profile', (data) => data.words.AFT?.board && !data.words.AFT?.tower && !data.words.AFT?.upgrade);
        await capture('campaign-discovered-board-word.png');
        await click(984, 31 - extraHeight);
        await waitForLog('WORDCRAFT_WAVE 1', index);
        if (screenshotPath) {
          for (let frame = 0; frame < 8; frame++) {
            if (frame === 3 || frame === 7) await click(862, 31 - extraHeight); // Cycle ×2, ×4, ×1.
            await delay(400);
            await capture(`combat-${frame}.png`);
          }
        }
        await waitForLog('WORDCRAFT_CLEARED', index, 90000);
        // The formation spends all ten letters. Publish from the refill to fund a swap.
        const fresh = await durableRecord('campaign', data => data.build.combat.wave === 1);
        if (fresh.build.ink !== 0) throw new Error('unexpected Ink balance');
        const dictionary = await readFile(new URL('../data/dictionary.txt', import.meta.url), 'utf8');
        const word = dictionary.split('\n').find(candidate => {
          if (candidate.length !== 3) return false;
          let letters = fresh.build.rack;
          for (const char of candidate) {
            if (!letters.includes(char)) return false;
            letters = letters.replace(char, '');
          }
          return !letters.startsWith('B');
        });
        if (!word) throw new Error('no publishable short word in refill');
        await typeText(word.toLowerCase());
        await publishDraft();
        const sale = await durableRecord('campaign', data => data.build.published && data.build.ink > 0);
        await capture('shop-ready.png');
        await click(920, 734 + extraHeight); // Inline Swap
        await nextFrame();
        await capture('shop-tiles.png');
        await typeText(sale.build.rack[0].toLowerCase());
        await pressKey('Enter', 13);
        await nextFrame();
        await capture('shop-letters.png');
        await typeText('b');
        await pressKey('Enter', 13); // B
        await durableRecord('campaign', (data) => data.build.combat.wave === 1 && data.build.ink === sale.build.ink - 1 && data.build.rack.startsWith('B'));
      }
      if (scenario === 'play') {
        const stoneIndex = gameLogs.length;
        await typeText('stone');
        await click(560 - 4.5 * cell, 96 - extraHeight); // STONE cell (0, 0).
        await waitForLog('WORDCRAFT_PLACED STONE', stoneIndex);
        const completionIndex = gameLogs.length;
        for (let wave = 1; wave <= 5; wave++) {
          const index = gameLogs.length;
          await click(984, 31 - extraHeight);
          await waitForLog(`WORDCRAFT_WAVE ${wave}`, index);
          await waitForLogAny(['WORDCRAFT_CLEARED', 'WORDCRAFT_COMPLETION'], index, 90000);
          if (gameLogs.slice(completionIndex).some((line) => line.includes('WORDCRAFT_COMPLETION'))) break;
        }
        await waitForLog('WORDCRAFT_COMPLETION', completionIndex);
        await delay(700);
        await capture('campaign-completion.png');
        await durableRecord('profile', (data) => data.words.FIRE?.tower && !data.words.STORM?.tower && data.words.STONE?.tower &&
          Object.values(data.campaigns).length === 2 && Object.values(data.campaigns).some(row => row.seed === 'STONE'));
        await reload();
        await reviewProfile(2, 2, 'populated');
        let dailyIndex = gameLogs.length;
        await pressKey('Tab', 9);
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_DAILY Official attempt available', dailyIndex);
        await capture('daily-available.png');
        await pressKey('Enter', 13);
        await nextFrame();
        await pressKey('Tab', 9);
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_READY', dailyIndex, 12000);
        const official = await durableRecord('campaign', (data) => data.daily?.official && data.build.buff);
        const date = official.daily.date;
        await durableRecord('profile', (data) => data.official?.[date]?.id === official.attempt);

        await reload();
        dailyIndex = gameLogs.length;
        await pressKey('Tab', 9); // Continue is focused.
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_DAILY Official attempt unfinished', dailyIndex);
        await capture('daily-unfinished.png');
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_RESTORED', dailyIndex, 12000);
        for (let wave = 1; wave <= official.build.level.waves.length; wave++) {
          const index = gameLogs.length;
          await click(984, 31 - extraHeight);
          await waitForLog(`WORDCRAFT_WAVE ${wave}`, index);
          await waitForLogAny(['WORDCRAFT_CLEARED', 'WORDCRAFT_COMPLETION'], index, 90000);
          if (gameLogs.slice(index).some((line) => line.includes('WORDCRAFT_COMPLETION'))) break;
        }
        await waitForLog('WORDCRAFT_COMPLETION', dailyIndex);
        await capture('daily-outcome.png');
        const shareIndex = gameLogs.length;
        // Exercise the selectable fallback under a denied clipboard write.
        await evaluate("Object.defineProperty(navigator, 'clipboard', { value: { writeText: () => Promise.reject(new Error('Clipboard denied')) } })");
        for (let tab = 0; tab < 3; tab++) await pressKey('Tab', 9); // Replay, Main menu, Copy result.
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_SHARE SELECTED', shareIndex);
        await capture('daily-share.png');
        await durableRecord('profile', (data) => data.campaigns?.[official.attempt]?.daily?.date === date &&
          Object.values(data.campaigns).filter((record) => record.daily?.official).length === 1);
        await reload();
        dailyIndex = gameLogs.length;
        await pressKey('Tab', 9);
        await pressKey('Enter', 13);
        await waitForLog('WORDCRAFT_DAILY Official result', dailyIndex);
        await capture('daily-completed.png');
        await pressKey('Enter', 13);
        const practice = await durableRecord('campaign', (data) => data.daily?.date === date && !data.daily.official);
        if (practice.attempt === official.attempt) throw new Error('practice reused the official attempt ID');
      }


    }

    await nextFrame();
    const shot = finalShot ?? await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
    const rendered = await evaluate(`(async () => {
      const image = new Image();
      image.src = 'data:image/png;base64,${shot.data}';
      await image.decode();
      const canvas = document.createElement('canvas');
      canvas.width = canvas.height = 32;
      const context = canvas.getContext('2d');
      context.drawImage(image, 0, 0, 32, 32);
      const { data } = context.getImageData(0, 0, 32, 32);
      const colors = new Set();
      for (let i = 0; i < data.length; i += 4) {
        colors.add((data[i] << 16) | (data[i + 1] << 8) | data[i + 2]);
      }
      return colors.size > 8;
    })()`);
    if (rendered.result?.value !== true) throw new Error('canvas did not render a varied frame');
    if (errors.length) throw new Error(errors.join('\n'));
    if (screenshotPath) {
      await mkdir(dirname(screenshotPath), { recursive: true });
      await writeFile(screenshotPath, Buffer.from(shot.data, 'base64'));
    }
    console.log(`browser smoke passed: ${scenario} at ${viewport}${screenshotPath ? ` (${screenshotPath})` : ''}`);
  } catch (error) {
    const diagnostics = [error.message, gameLogs.slice(-10).join('\n'), stderr.trim()].filter(Boolean);
    throw new Error(diagnostics.join('\n'));
  } finally {
    socket?.close();
    if (child.exitCode === null && child.signalCode === null && child.pid) {
      stop();
      await Promise.race([closed, delay(2500, undefined, { ref: false })]);
      if (child.exitCode === null && child.signalCode === null) child.kill('SIGKILL');
    }
    await closed;
    process.removeListener('SIGTERM', stop);
    process.removeListener('SIGINT', stop);
    await rm(profile, { recursive: true, force: true, maxRetries: 3 });
  }
}

main().catch((error) => {
  console.error(`browser smoke failed: ${error.message}`);
  process.exitCode = 1;
});
