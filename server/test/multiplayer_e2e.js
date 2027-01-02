'use strict';

/**
 * End-to-end multi-process Godot multiplayer validation runner.
 * Spawns real Godot headless instances (Host + Guests) against:
 *   1) Real local Node.js WebSocket relay server (3 peers: Host + 2 Guests, 2 rounds)
 *   2) Real built-in Godot LAN WebSocket host (2 peers: LAN Host + LAN Guest, 2 rounds)
 *
 * Verifies full match start -> faceoff -> live play -> goals -> GAME_OVER -> Return to Lobby
 * (plus Round 2 mid-match pause -> Return to Lobby) with ZERO player disconnects.
 */

const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const { createRelayServer } = require('../index');

const REPO_ROOT = path.resolve(__dirname, '..', '..');
const GAME_DIR = path.join(REPO_ROOT, 'game');

function resolveGodotBinary() {
  if (process.env.GODOT_BIN && fs.existsSync(process.env.GODOT_BIN)) {
    return process.env.GODOT_BIN;
  }
  const candidates = [
    path.resolve(REPO_ROOT, '..', 'Godot_console.exe'),
    path.resolve(REPO_ROOT, '..', 'Godot.exe'),
    'godot',
  ];
  for (const c of candidates) {
    if (c === 'godot' || fs.existsSync(c)) return c;
  }
  return 'godot';
}

function spawnGodotPeer(godotBin, label, userArgs) {
  const args = [
    '--headless',
    '--path',
    GAME_DIR,
    '-s',
    'res://scripts/tests/MultiplayerVerify.gd',
    '--',
    ...userArgs,
  ];

  const child = spawn(godotBin, args, {
    cwd: REPO_ROOT,
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  const lines = [];
  const lineWaiters = [];
  let buf = '';

  const onChunk = (chunk, isErr) => {
    const text = chunk.toString('utf8');
    buf += text;
    const parts = buf.split(/\r?\n/);
    buf = parts.pop();
    for (const raw of parts) {
      const line = raw.trim();
      if (!line) continue;
      lines.push(line);
      if (
        line.startsWith('[MP:') ||
        line.startsWith('ROOM_CODE=') ||
        line.startsWith('LAN_PORT=') ||
        line === 'HOST_OK' ||
        line === 'GUEST_OK' ||
        line.includes('FAIL') ||
        line.includes('SCRIPT ERROR') ||
        (isErr && line.includes('ERROR:') && !line.includes('OpenXR') && !line.includes('XR instance'))
      ) {
        console.log(`  [${label}] ${line}`);
      }
      for (let i = lineWaiters.length - 1; i >= 0; i--) {
        const w = lineWaiters[i];
        if (w.match(line)) {
          clearTimeout(w.timer);
          lineWaiters.splice(i, 1);
          w.resolve(line);
        }
      }
    }
  };

  child.stdout.on('data', (d) => onChunk(d, false));
  child.stderr.on('data', (d) => onChunk(d, true));

  const exitPromise = new Promise((resolve) => {
    child.on('exit', (code, signal) => {
      for (const w of lineWaiters.splice(0)) {
        clearTimeout(w.timer);
        w.reject(new Error(`[${label}] Exited early with code ${code} (signal ${signal})`));
      }
      resolve({ code, signal });
    });
  });

  function waitForLine(matchFn, timeoutMs = 30000) {
    const existing = lines.find(matchFn);
    if (existing) return Promise.resolve(existing);
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const idx = lineWaiters.findIndex((w) => w.timer === timer);
        if (idx >= 0) lineWaiters.splice(idx, 1);
        reject(new Error(`[${label}] Timed out waiting for expected output after ${timeoutMs}ms`));
      }, timeoutMs);
      lineWaiters.push({ match: matchFn, resolve, reject, timer });
    });
  }

  function killSafe() {
    if (!child.killed && child.exitCode === null) {
      try {
        child.kill('SIGTERM');
      } catch {
        // ignore
      }
    }
  }

  return { child, exitPromise, waitForLine, killSafe, lines };
}

async function runRelayE2E(godotBin) {
  console.log('\n=== Scenario 1: Online Relay Multiplayer (Host + 2 Guests, 2 Rounds -> Return to Lobby) ===');
  const { server, rooms } = createRelayServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const wsUrl = `ws://127.0.0.1:${port}/ws`;

  const peers = [];
  try {
    const host = spawnGodotPeer(godotBin, 'RelayHost', [
      '--mode=relay',
      '--role=host',
      '--name=HostCap',
      `--url=${wsUrl}`,
      '--expected-players=3',
      '--rounds=2',
    ]);
    peers.push(host);

    const codeLine = await host.waitForLine((l) => l.startsWith('ROOM_CODE='), 75000);
    const code = codeLine.slice('ROOM_CODE='.length).trim();
    assert.equal(code.length, 4, `Expected 4-char room code, got "${code}"`);

    const guest1 = spawnGodotPeer(godotBin, 'RelayGuest1', [
      '--mode=relay',
      '--role=guest',
      '--name=SkaterOne',
      `--url=${wsUrl}`,
      `--code=${code}`,
      '--rounds=2',
    ]);
    const guest2 = spawnGodotPeer(godotBin, 'RelayGuest2', [
      '--mode=relay',
      '--role=guest',
      '--name=SkaterTwo',
      `--url=${wsUrl}`,
      `--code=${code}`,
      '--rounds=2',
    ]);
    peers.push(guest1, guest2);

    const [hostRes, g1Res, g2Res] = await Promise.all([
      host.exitPromise,
      guest1.exitPromise,
      guest2.exitPromise,
    ]);

    assert.equal(hostRes.code, 0, `RelayHost exited with code ${hostRes.code}`);
    assert.equal(g1Res.code, 0, `RelayGuest1 exited with code ${g1Res.code}`);
    assert.equal(g2Res.code, 0, `RelayGuest2 exited with code ${g2Res.code}`);
    assert.ok(host.lines.includes('HOST_OK'), 'RelayHost did not report HOST_OK');
    assert.ok(guest1.lines.includes('GUEST_OK'), 'RelayGuest1 did not report GUEST_OK');
    assert.ok(guest2.lines.includes('GUEST_OK'), 'RelayGuest2 did not report GUEST_OK');

    // Wait briefly for socket close cleanup on relay
    await new Promise((r) => setTimeout(r, 200));
    assert.equal(rooms.size, 0, 'Relay room should clean up after all test peers exit');
    console.log('[OK] Scenario 1 PASSED: 3 peers played full match + Round 2 and returned to lobby with 0 disconnects!');
  } finally {
    for (const p of peers) p.killSafe();
    await new Promise((resolve) => server.close(resolve));
  }
}

async function runLanE2E(godotBin) {
  console.log('\n=== Scenario 2: Built-in LAN Multiplayer (LAN Host + LAN Guest, 2 Rounds -> Return to Lobby) ===');
  const peers = [];
  try {
    const host = spawnGodotPeer(godotBin, 'LanHost', [
      '--mode=lan',
      '--role=host',
      '--name=LanCap',
      '--port=17777',
      '--expected-players=2',
      '--rounds=2',
    ]);
    peers.push(host);

    const portLine = await host.waitForLine((l) => l.startsWith('LAN_PORT='), 75000);
    const lanPort = portLine.slice('LAN_PORT='.length).trim();

    const guest = spawnGodotPeer(godotBin, 'LanGuest', [
      '--mode=lan',
      '--role=guest',
      '--name=LanSkater',
      '--host-ip=127.0.0.1',
      `--port=${lanPort}`,
      '--rounds=2',
    ]);
    peers.push(guest);

    const [hostRes, guestRes] = await Promise.all([
      host.exitPromise,
      guest.exitPromise,
    ]);

    assert.equal(hostRes.code, 0, `LanHost exited with code ${hostRes.code}`);
    assert.equal(guestRes.code, 0, `LanGuest exited with code ${guestRes.code}`);
    assert.ok(host.lines.includes('HOST_OK'), 'LanHost did not report HOST_OK');
    assert.ok(guest.lines.includes('GUEST_OK'), 'LanGuest did not report GUEST_OK');
    console.log('[OK] Scenario 2 PASSED: LAN host & guest played full match + Round 2 and returned to lobby with 0 disconnects!');
  } finally {
    for (const p of peers) p.killSafe();
  }
}

async function main() {
  const godotBin = resolveGodotBinary();
  console.log(`Using Godot binary: ${godotBin}`);
  await runRelayE2E(godotBin);
  await runLanE2E(godotBin);
  console.log('\n=== ALL MULTIPLAYER END-TO-END VALIDATIONS PASSED! ===');
}

main().catch((err) => {
  console.error('\nMULTIPLAYER E2E FAILED:', err);
  process.exit(1);
});
