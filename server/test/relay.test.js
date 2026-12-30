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

    ws.on('message', (data) => {
      const msg = JSON.parse(data.toString('utf8'));
      if (waiters.length > 0) {
        waiters.shift()(msg);
      } else {
        queue.push(msg);
      }
    });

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

    // Cleanup on disconnect
    host.close();
    const peerLeft = await guest.nextMessage();
    assert.equal(peerLeft.type, 'peer_left');
    assert.equal(peerLeft.newHostId, 2);

    guest.close();
    await new Promise((r) => setTimeout(r, 100));
    assert.equal(rooms.size, 0);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
