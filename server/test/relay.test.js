'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { WebSocket } = require('ws');
const { createRelayServer } = require('../index');

function connectWs(url) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const queue = [];
    const waiters = [];
    const binQueue = [];
    const binWaiters = [];

    ws.on('message', (data, isBinary) => {
      if (isBinary) {
        const buf = Buffer.isBuffer(data) ? data : Buffer.from(data);
        if (binWaiters.length > 0) {
          binWaiters.shift()(buf);
        } else {
          binQueue.push(buf);
        }
        return;
      }
      const msg = JSON.parse(data.toString('utf8'));
      if (waiters.length > 0) {
        waiters.shift()(msg);
      } else {
        queue.push(msg);
      }
    });

    ws.nextBinary = () => {
      if (binQueue.length > 0) return Promise.resolve(binQueue.shift());
      return new Promise((res, rej) => {
        const timer = setTimeout(() => rej(new Error('Timed out waiting for binary WS frame')), 3000);
        binWaiters.push((b) => {
          clearTimeout(timer);
          res(b);
        });
      });
    };

    ws.nextMessage = () => {
      if (queue.length > 0) return Promise.resolve(queue.shift());
      return new Promise((res, rej) => {
        const timer = setTimeout(() => rej(new Error('Timed out waiting for WS message')), 3000);
        waiters.push((m) => {
          clearTimeout(timer);
          res(m);
        });
      });
    };

    ws.on('open', () => resolve(ws));
    ws.on('error', reject);
  });
}

test('PUCK POP! relay server handles rooms, joining, relaying, ping, and cleanup', async () => {
  const { server, rooms } = createRelayServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseHttp = `http://127.0.0.1:${port}`;
  const wsUrl = `ws://127.0.0.1:${port}/ws`;

  try {
    // Health check
    const healthRes = await fetch(`${baseHttp}/health`);
    assert.equal(healthRes.status, 200);
    const health = await healthRes.json();
    assert.equal(health.ok, true);
    assert.equal(health.rooms, 0);

    // Host creates room
    const host = await connectWs(wsUrl);
    host.send(JSON.stringify({ type: 'create_room', name: 'CaptainIce', settings: { scoreLimit: 5 } }));
    const created = await host.nextMessage();
    assert.equal(created.type, 'room_created');
    assert.equal(created.peerId, 1);
    assert.equal(created.code.length, 4);
    assert.equal(rooms.size, 1);

    // Guest joins room
    const guest = await connectWs(wsUrl);
    guest.send(JSON.stringify({ type: 'join_room', code: created.code, name: 'SlapshotSam' }));
    const joined = await guest.nextMessage();
    assert.equal(joined.type, 'room_joined');
    assert.equal(joined.peerId, 2);
    assert.equal(joined.players.length, 2);

    const hostNotif = await host.nextMessage();
    assert.equal(hostNotif.type, 'peer_joined');
    assert.equal(hostNotif.peerId, 2);

    // Relay snapshot from host to guest
    host.send(JSON.stringify({ type: 'relay', to: 0, payload: { kind: 'snap', puck: [1, 2, 3] } }));
    const relayed = await guest.nextMessage();
    assert.equal(relayed.type, 'relay');
    assert.equal(relayed.from, 1);
    assert.deepEqual(relayed.payload, { kind: 'snap', puck: [1, 2, 3] });

    // Ping/pong
    guest.send(JSON.stringify({ type: 'ping', t: 12345 }));
    const pong = await guest.nextMessage();
    assert.equal(pong.type, 'pong');
    assert.equal(pong.t, 12345);

    // Binary proximity voice frame relay + authoritative peerId stamping (anti-spoof)
    const spoofedVoice = Buffer.alloc(40);
    spoofedVoice[0] = 0x56; // 'V' magic
    spoofedVoice.writeUInt16LE(999, 1); // Spoofed peerId; relay must overwrite with 2
    spoofedVoice.writeUInt16LE(42, 3);  // seq
    spoofedVoice[5] = 0x04;             // FLAG_TEAM_ONLY
    guest.send(spoofedVoice, { binary: true });

    const rxVoice = await host.nextBinary();
    assert.equal(rxVoice.length, 40);
    assert.equal(rxVoice[0], 0x56);
    assert.equal(rxVoice.readUInt16LE(1), 2);
    assert.equal(rxVoice.readUInt16LE(3), 42);
    assert.equal(rxVoice[5], 0x04);

    // Invalid / oversized binary frame is safely ignored
    guest.send(Buffer.from([0x00, 0x01, 0x02]), { binary: true });
    guest.send(Buffer.alloc(2048, 0x56), { binary: true });

    // Cleanup on disconnect
    host.close();
    const peerLeft = await guest.nextMessage();
    assert.equal(peerLeft.type, 'peer_left');
    assert.equal(peerLeft.newHostId, 2);

    guest.close();
    await new Promise((r) => setTimeout(r, 100));
    assert.equal(rooms.size, 0);

    // Host close_room disconnects all guests and deletes room immediately + version mismatch rejection
    const host2 = await connectWs(wsUrl);
    host2.send(JSON.stringify({ type: 'create_room', name: 'HostTwo', version: 'v0.2.1', settings: {} }));
    const created2 = await host2.nextMessage();
    const badGuest = await connectWs(wsUrl);
    badGuest.send(JSON.stringify({ type: 'join_room', code: created2.code, name: 'OldClient', version: 'v0.1.0' }));
    const mismatchMsg = await badGuest.nextMessage();
    assert.equal(mismatchMsg.type, 'error');
    assert.equal(mismatchMsg.code, 'version_mismatch');
    badGuest.close();

    const guest2 = await connectWs(wsUrl);
    guest2.send(JSON.stringify({ type: 'join_room', code: created2.code, name: 'GuestTwo', version: 'v0.2.1' }));
    await guest2.nextMessage();
    await host2.nextMessage();

    host2.send(JSON.stringify({ type: 'close_room', reason: 'Host closed the match.' }));
    const closedMsg = await guest2.nextMessage();
    assert.equal(closedMsg.type, 'room_closed');
    assert.equal(closedMsg.reason, 'Host closed the match.');
    const leftMsg = await host2.nextMessage();
    assert.equal(leftMsg.type, 'left_room');
    assert.equal(rooms.size, 0);

    host2.close();
    guest2.close();
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('PUCK POP! relay preserves all connected players across full match and return to lobby', async () => {
  const { server, rooms } = createRelayServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const wsUrl = `ws://127.0.0.1:${port}/ws`;

  let host;
  let guest1;
  let guest2;
  try {
    host = await connectWs(wsUrl);
    guest1 = await connectWs(wsUrl);
    guest2 = await connectWs(wsUrl);

    let unexpectedClose = false;
    for (const sock of [host, guest1, guest2]) {
      sock.on('close', () => {
        unexpectedClose = true;
      });
    }

    // 1. Create room & join 2 guests in lobby
    host.send(JSON.stringify({ type: 'create_room', name: 'HostCap', version: 'v1', settings: { team_size: 3, score_limit: 2 } }));
    const created = await host.nextMessage();
    assert.equal(created.type, 'room_created');
    const code = created.code;

    guest1.send(JSON.stringify({ type: 'join_room', code, name: 'GuestOne', version: 'v1' }));
    const g1Joined = await guest1.nextMessage();
    assert.equal(g1Joined.type, 'room_joined');
    assert.equal(g1Joined.inMatch, false);
    assert.equal(g1Joined.players.length, 2);
    await host.nextMessage(); // peer_joined

    guest2.send(JSON.stringify({ type: 'join_room', code, name: 'GuestTwo', version: 'v1' }));
    const g2Joined = await guest2.nextMessage();
    assert.equal(g2Joined.type, 'room_joined');
    assert.equal(g2Joined.inMatch, false);
    assert.equal(g2Joined.players.length, 3);
    await host.nextMessage(); // peer_joined
    await guest1.nextMessage(); // peer_joined

    // 2. Host starts match (inMatch: true)
    host.send(JSON.stringify({ type: 'update_settings', settings: { team_size: 3, score_limit: 2 }, inMatch: true }));
    for (const sock of [host, guest1, guest2]) {
      const upd = await sock.nextMessage();
      assert.equal(upd.type, 'room_updated');
      assert.equal(upd.inMatch, true);
      assert.equal(upd.players.length, 3);
    }
    assert.equal(rooms.get(code).inMatch, true);

    // 3. Exchange match snapshots, client inputs, goal & gameover events
    host.send(JSON.stringify({ type: 'relay', to: 0, payload: { kind: 'snap', bs: 0, cs: 0, ph: 2 } }));
    assert.equal((await guest1.nextMessage()).payload.kind, 'snap');
    assert.equal((await guest2.nextMessage()).payload.kind, 'snap');

    guest1.send(JSON.stringify({ type: 'relay', to: 1, payload: { kind: 'inp', d: { mv: [0, 1] } } }));
    const rxInp = await host.nextMessage();
    assert.equal(rxInp.from, g1Joined.peerId);
    assert.equal(rxInp.payload.kind, 'inp');

    host.send(JSON.stringify({ type: 'relay', to: 0, payload: { kind: 'ev', ev: 'gameover', d: { winner: 0, bs: 2, cs: 0 } } }));
    assert.equal((await guest1.nextMessage()).payload.ev, 'gameover');
    assert.equal((await guest2.nextMessage()).payload.ev, 'gameover');

    // 4. Host returns everyone to lobby (inMatch: false)
    host.send(JSON.stringify({ type: 'update_settings', settings: { team_size: 3, score_limit: 2 }, inMatch: false }));
    for (const sock of [host, guest1, guest2]) {
      const upd = await sock.nextMessage();
      assert.equal(upd.type, 'room_updated');
      assert.equal(upd.inMatch, false);
      assert.equal(upd.players.length, 3);
    }
    assert.equal(rooms.get(code).inMatch, false);
    assert.equal(rooms.get(code).peers.size, 3);

    // 5. Verify all peers remain active & can update meta in lobby after returning
    guest2.send(JSON.stringify({ type: 'set_meta', team: 2, ready: true }));
    for (const sock of [host, guest1, guest2]) {
      const upd = await sock.nextMessage();
      assert.equal(upd.type, 'room_updated');
      assert.equal(upd.inMatch, false);
      assert.equal(upd.players.length, 3);
    }
    assert.equal(unexpectedClose, false, 'No player should disconnect during match or return to lobby');
  } finally {
    if (host) host.close();
    if (guest1) guest1.close();
    if (guest2) guest2.close();
    await new Promise((resolve) => server.close(resolve));
  }
});

test('appearance cosmetics sanitize and sync across create_room, join_room, and set_meta', async () => {
  const { server } = createRelayServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const wsUrl = `ws://127.0.0.1:${port}/ws`;

  let host;
  let guest;
  try {
    host = await connectWs(wsUrl);
    guest = await connectWs(wsUrl);

    host.send(JSON.stringify({
      type: 'create_room',
      name: 'StyleHost',
      appearance: { jn: 88, hc: 7, ac: 7, ey: 3, bd: 2, tp: 6, sh: 4, gl: 3, sk: 2, lh: true, gp: 4, gm: 1, rh: 3, ra: 2, rw: 1 },
    }));
    const created = await host.nextMessage();
    assert.equal(created.type, 'room_created');
    assert.equal(created.players[0].appearance.jn, 88);
    assert.equal(created.players[0].appearance.ac, 7);
    assert.equal(created.players[0].appearance.rh, 3);
    assert.equal(created.players[0].appearance.lh, true);

    // Join with out-of-range fields -> must be clamped safely
    guest.send(JSON.stringify({
      type: 'join_room',
      code: created.code,
      name: 'StyleGuest',
      appearance: { jn: 999, hc: -3, ac: 99, rh: 42 },
    }));
    const joined = await guest.nextMessage();
    assert.equal(joined.type, 'room_joined');
    const gEntry = joined.players.find((p) => p.peerId === joined.peerId);
    assert.equal(gEntry.appearance.jn, 99);
    assert.equal(gEntry.appearance.hc, 0);
    assert.equal(gEntry.appearance.ac, 7);
    assert.equal(gEntry.appearance.rh, 3);
    await host.nextMessage(); // peer_joined

    // Update appearance in lobby via set_meta
    guest.send(JSON.stringify({
      type: 'set_meta',
      name: 'StyleGuest',
      team: gEntry.team,
      ready: true,
      colorIndex: 4,
      appearance: { jn: 42, hc: 4, ac: 6, ey: 4, gp: 2, ra: 3 },
    }));
    const updHost = await host.nextMessage();
    const updGuest = await guest.nextMessage();
    assert.equal(updHost.type, 'room_updated');
    assert.equal(updGuest.type, 'room_updated');
    const updatedGuest = updHost.players.find((p) => p.peerId === joined.peerId);
    assert.equal(updatedGuest.appearance.jn, 42);
    assert.equal(updatedGuest.appearance.hc, 4);
    assert.equal(updatedGuest.appearance.ac, 6);
    assert.equal(updatedGuest.appearance.ra, 3);
  } finally {
    if (host) host.close();
    if (guest) guest.close();
    await new Promise((resolve) => server.close(resolve));
  }
});

test('lobby ready-up, inMenu pause state, and reset on return to lobby', async () => {
  const { server } = createRelayServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const wsUrl = `ws://127.0.0.1:${port}/ws`;

  let host;
  let guest;
  try {
    host = await connectWs(wsUrl);
    guest = await connectWs(wsUrl);

    host.send(JSON.stringify({ type: 'create_room', name: 'ReadyHost' }));
    const created = await host.nextMessage();
    assert.equal(created.players[0].ready, false);
    assert.equal(created.players[0].inMenu, false);

    guest.send(JSON.stringify({ type: 'join_room', code: created.code, name: 'ReadyGuest' }));
    const joined = await guest.nextMessage();
    await host.nextMessage(); // peer_joined
    const gEntry = joined.players.find((p) => p.peerId === joined.peerId);
    assert.equal(gEntry.ready, false);
    assert.equal(gEntry.inMenu, false);

    // Guest readies up, then enters customization menu (ready stays true, inMenu becomes true)
    guest.send(JSON.stringify({ type: 'set_meta', team: gEntry.team, ready: true, inMenu: true }));
    const upd1 = await host.nextMessage();
    await guest.nextMessage();
    const pausedGuest = upd1.players.find((p) => p.peerId === joined.peerId);
    assert.equal(pausedGuest.ready, true);
    assert.equal(pausedGuest.inMenu, true);

    // Guest returns from menu -> inMenu becomes false, ready stays true
    guest.send(JSON.stringify({ type: 'set_meta', team: gEntry.team, ready: true, inMenu: false }));
    const upd2 = await host.nextMessage();
    await guest.nextMessage();
    const greenGuest = upd2.players.find((p) => p.peerId === joined.peerId);
    assert.equal(greenGuest.ready, true);
    assert.equal(greenGuest.inMenu, false);

    // Start match and return to lobby -> ready and inMenu reset to false for everyone
    host.send(JSON.stringify({ type: 'update_settings', settings: { team_size: 3 }, inMatch: true }));
    await host.nextMessage();
    await guest.nextMessage();
    host.send(JSON.stringify({ type: 'update_settings', settings: { team_size: 3 }, inMatch: false }));
    const backHost = await host.nextMessage();
    await guest.nextMessage();
    for (const p of backHost.players) {
      assert.equal(p.ready, false);
      assert.equal(p.inMenu, false);
    }
  } finally {
    if (host) host.close();
    if (guest) guest.close();
    await new Promise((resolve) => server.close(resolve));
  }
});
