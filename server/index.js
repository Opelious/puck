'use strict';

const http = require('node:http');
const { WebSocketServer, WebSocket } = require('ws');

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const MAX_PLAYERS_PER_ROOM = 8;
const MAX_ROOMS = 250;
const HEARTBEAT_MS = 25000;

function sanitizeName(raw) {
  const cleaned = String(raw || 'Skater')
    .replace(/[^\w\s\-!.]/g, '')
    .trim()
    .slice(0, 18);
  return cleaned || 'Skater';
}

function sanitizeCode(raw) {
  return String(raw || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, 6);
}

function generateRoomCode(rooms) {
  for (let attempt = 0; attempt < 64; attempt++) {
    let code = '';
    for (let i = 0; i < 4; i++) {
      code += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
    }
    if (!rooms.has(code)) return code;
  }
  return String(Math.floor(100000 + Math.random() * 899999));
}

function safeSend(ws, obj) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(obj));
  }
}

function createRelayServer() {
  const rooms = new Map();
  const startedAt = Date.now();

  function getStats() {
    let players = 0;
    for (const room of rooms.values()) {
      players += room.peers.size;
    }
    return {
      ok: true,
      service: 'puck-pop-relay',
      rooms: rooms.size,
      players,
      uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    };
  }

  function serializePeers(room) {
    return Array.from(room.peers.values()).map((p) => ({
      peerId: p.peerId,
      name: p.name,
      team: p.team,
      ready: p.ready,
      colorIndex: p.colorIndex,
      isHost: p.peerId === room.hostId,
    }));
  }

  function removePeer(ws) {
    const code = ws._roomCode;
    if (!code) return;
    const room = rooms.get(code);
    ws._roomCode = null;
    const peerId = ws._peerId;
    ws._peerId = null;

    if (!room) return;
    room.peers.delete(peerId);

    if (room.peers.size === 0) {
      rooms.delete(code);
      return;
    }

    if (peerId === room.hostId) {
      // Promote earliest remaining peer to host or notify room closed
      const nextHost = room.peers.values().next().value;
      room.hostId = nextHost.peerId;
      for (const peer of room.peers.values()) {
        safeSend(peer.ws, {
          type: 'peer_left',
          peerId,
          newHostId: room.hostId,
          players: serializePeers(room),
        });
      }
    } else {
      for (const peer of room.peers.values()) {
        safeSend(peer.ws, {
          type: 'peer_left',
          peerId,
          newHostId: room.hostId,
          players: serializePeers(room),
        });
      }
    }
  }

  const server = http.createServer((req, res) => {
    const urlPath = (req.url || '/').split('?')[0];

    if (urlPath === '/health') {
      const body = JSON.stringify(getStats());
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Access-Control-Allow-Origin': '*',
      });
      res.end(body);
      return;
    }

    if (urlPath === '/api/rooms') {
      const list = [];
      for (const [code, room] of rooms.entries()) {
        list.push({
          code,
          players: room.peers.size,
          maxPlayers: room.maxPlayers,
          inMatch: Boolean(room.inMatch),
        });
      }
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Access-Control-Allow-Origin': '*',
      });
      res.end(JSON.stringify({ ok: true, count: list.length, rooms: list }));
      return;
    }

    if (urlPath === '/') {
      const stats = getStats();
      const host = req.headers.host || 'localhost:8080';
      const proto = req.headers['x-forwarded-proto'] === 'https' ? 'wss' : 'ws';
      const wsUrl = `${proto}://${host}/ws`;
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(`<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>PUCK POP! Multiplayer Relay</title>
  <style>
    :root { --bg:#dff6ff; --card:#ffffff; --blue:#2bb8ff; --coral:#ff6b8b; --ink:#1d2b44; --mint:#33d6a6; }
    * { box-sizing:border-box; }
    body { margin:0; font-family:ui-rounded, "Nunito", system-ui, -apple-system, sans-serif; background:radial-gradient(circle at top,#eefbff 0%,#cceeff 100%); color:var(--ink); min-height:100vh; display:grid; place-items:center; padding:24px; }
    .card { width:min(560px,100%); background:var(--card); border-radius:28px; padding:32px; box-shadow:0 18px 45px rgba(29,43,68,0.14); border:4px solid #fff; }
    .pill { display:inline-flex; align-items:center; gap:8px; background:#e7fff6; color:#0c8a64; font-weight:800; padding:6px 14px; border-radius:999px; font-size:13px; }
    .dot { width:10px; height:10px; border-radius:50%; background:var(--mint); display:inline-block; }
    h1 { margin:14px 0 8px; font-size:34px; letter-spacing:-0.02em; }
    h1 span { color:var(--coral); }
    p { margin:0 0 18px; line-height:1.55; color:#4b5c7a; }
    .stats { display:grid; grid-template-columns:repeat(3,1fr); gap:12px; margin:20px 0; }
    .stat { background:#f4fbff; border-radius:18px; padding:14px; text-align:center; }
    .stat strong { display:block; font-size:26px; color:var(--blue); }
    .stat span { font-size:12px; font-weight:700; color:#647899; text-transform:uppercase; }
    code { display:block; background:#1d2b44; color:#7ef0ff; padding:12px 16px; border-radius:14px; font-size:14px; word-break:break-all; }
  </style>
</head>
<body>
  <main class="card">
    <div class="pill"><span class="dot"></span> RELAY ONLINE</div>
    <h1>PUCK <span>POP!</span> Relay</h1>
    <p>Live room-code multiplayer relay for the <strong>PUCK POP!</strong> Godot 4 first-person hockey game. Create a 4-letter room in-game and share the code with friends.</p>
    <div class="stats">
      <div class="stat"><strong>${stats.rooms}</strong><span>Active Rooms</span></div>
      <div class="stat"><strong>${stats.players}</strong><span>Players Online</span></div>
      <div class="stat"><strong>${stats.uptimeSeconds}s</strong><span>Uptime</span></div>
    </div>
    <p style="margin-bottom:8px;font-weight:700;color:#1d2b44;">WebSocket Endpoint</p>
    <code>${wsUrl}</code>
  </main>
</body>
</html>`);
      return;
    }

    res.writeHead(404, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ ok: false, error: 'not_found' }));
  });

  const wss = new WebSocketServer({
    server,
    maxPayload: 256 * 1024,
  });

  wss.on('connection', (ws) => {
    ws.isAlive = true;
    ws._roomCode = null;
    ws._peerId = null;

    ws.on('pong', () => {
      ws.isAlive = true;
    });

    ws.on('message', (rawBuf) => {
      let msg;
      try {
        msg = JSON.parse(rawBuf.toString('utf8'));
      } catch {
        safeSend(ws, { type: 'error', code: 'bad_json', message: 'Invalid JSON payload' });
        return;
      }
      if (!msg || typeof msg.type !== 'string') return;

      switch (msg.type) {
        case 'ping': {
          safeSend(ws, { type: 'pong', t: msg.t ?? Date.now() });
          break;
        }

        case 'create_room': {
          if (ws._roomCode) removePeer(ws);
          if (rooms.size >= MAX_ROOMS) {
            safeSend(ws, { type: 'error', code: 'server_full', message: 'Relay server is at room capacity' });
            return;
          }
          const code = generateRoomCode(rooms);
          const name = sanitizeName(msg.name);
          const room = {
            code,
            hostId: 1,
            nextPeerId: 2,
            maxPlayers: MAX_PLAYERS_PER_ROOM,
            inMatch: false,
            settings: typeof msg.settings === 'object' && msg.settings !== null ? msg.settings : {},
            peers: new Map(),
          };
          room.peers.set(1, {
            peerId: 1,
            name,
            team: 0,
            ready: true,
            colorIndex: 0,
            ws,
          });
          rooms.set(code, room);
          ws._roomCode = code;
          ws._peerId = 1;

          safeSend(ws, {
            type: 'room_created',
            code,
            peerId: 1,
            hostId: 1,
            settings: room.settings,
            players: serializePeers(room),
          });
          break;
        }

        case 'join_room': {
          if (ws._roomCode) removePeer(ws);
          const code = sanitizeCode(msg.code);
          const room = rooms.get(code);
          if (!room) {
            safeSend(ws, { type: 'error', code: 'room_not_found', message: `Room "${code}" not found` });
            return;
          }
          if (room.peers.size >= room.maxPlayers) {
            safeSend(ws, { type: 'error', code: 'room_full', message: 'Room is full' });
            return;
          }

          const peerId = room.nextPeerId++;
          const name = sanitizeName(msg.name);
          // Auto-balance team assignment
          let blueCount = 0;
          let coralCount = 0;
          for (const p of room.peers.values()) {
            if (p.team === 0) blueCount++;
            else if (p.team === 1) coralCount++;
          }
          const team = blueCount <= coralCount ? 0 : 1;

          room.peers.set(peerId, {
            peerId,
            name,
            team,
            ready: true,
            colorIndex: (peerId - 1) % 6,
            ws,
          });
          ws._roomCode = code;
          ws._peerId = peerId;

          const players = serializePeers(room);
          safeSend(ws, {
            type: 'room_joined',
            code,
            peerId,
            hostId: room.hostId,
            settings: room.settings,
            inMatch: room.inMatch,
            players,
          });

          for (const peer of room.peers.values()) {
            if (peer.peerId !== peerId) {
              safeSend(peer.ws, {
                type: 'peer_joined',
                peerId,
                name,
                team,
                players,
              });
            }
          }
          break;
        }

        case 'set_meta': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room) return;
          const peer = room.peers.get(ws._peerId);
          if (!peer) return;

          if (typeof msg.name === 'string') peer.name = sanitizeName(msg.name);
          if (msg.team === 0 || msg.team === 1 || msg.team === 2) peer.team = msg.team;
          if (typeof msg.ready === 'boolean') peer.ready = msg.ready;
          if (Number.isInteger(msg.colorIndex)) peer.colorIndex = Math.abs(msg.colorIndex) % 6;

          const players = serializePeers(room);
          for (const p of room.peers.values()) {
            safeSend(p.ws, {
              type: 'room_updated',
              hostId: room.hostId,
              settings: room.settings,
              inMatch: room.inMatch,
              players,
            });
          }
          break;
        }

        case 'update_settings': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room || ws._peerId !== room.hostId) return;
          if (typeof msg.settings === 'object' && msg.settings !== null) {
            room.settings = msg.settings;
          }
          if (typeof msg.inMatch === 'boolean') {
            room.inMatch = msg.inMatch;
          }
          const players = serializePeers(room);
          for (const p of room.peers.values()) {
            safeSend(p.ws, {
              type: 'room_updated',
              hostId: room.hostId,
              settings: room.settings,
              inMatch: room.inMatch,
              players,
            });
          }
          break;
        }

        case 'relay': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room) return;
          const to = Number.isInteger(msg.to) ? msg.to : 0;
          const out = JSON.stringify({
            type: 'relay',
            from: ws._peerId,
            payload: msg.payload,
          });
          if (to > 0) {
            const target = room.peers.get(to);
            if (target && target.ws.readyState === WebSocket.OPEN) {
              target.ws.send(out);
            }
          } else {
            for (const peer of room.peers.values()) {
              if (peer.peerId !== ws._peerId && peer.ws.readyState === WebSocket.OPEN) {
                peer.ws.send(out);
              }
            }
          }
          break;
        }

        case 'leave_room': {
          removePeer(ws);
          safeSend(ws, { type: 'left_room' });
          break;
        }

        default:
          break;
      }
    });

    ws.on('close', () => {
      removePeer(ws);
    });

    ws.on('error', () => {
      removePeer(ws);
    });
  });

  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) {
        removePeer(ws);
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      ws.ping();
    }
  }, HEARTBEAT_MS);

  server.on('close', () => {
    clearInterval(heartbeat);
  });

  return { server, wss, rooms };
}

if (require.main === module) {
  const port = Number(process.env.PORT) || 8080;
  const { server } = createRelayServer();
  server.listen(port, '0.0.0.0', () => {
    console.log(`PUCK POP! relay listening on 0.0.0.0:${port}`);
  });
}

module.exports = { createRelayServer };
