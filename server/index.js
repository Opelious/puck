'use strict';

const http = require('node:http');
const { WebSocketServer, WebSocket } = require('ws');

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const MAX_ACTIVE_PLAYERS = 14; // 5v5 skaters (10) + 2 Goalies + 2 Referees
const MAX_PLAYERS_PER_ROOM = 64; // 14 active players + anyone who wants to spectate!
const MAX_ROOMS = 250;
const HEARTBEAT_MS = 30000;
const MAX_MISSED_HEARTBEATS = 2;
const VOICE_MAGIC = 0x56; // 'V' binary voice frame
const VOICE_MIN_BYTES = 9;
const VOICE_MAX_BYTES = 1024;
const VOICE_MAX_PKTS_PER_SEC = 40;

function getRoomTeamSize(room) {
  const raw = Number(room.settings && room.settings.team_size);
  if (Number.isFinite(raw) && raw >= 1) return Math.min(5, Math.max(1, Math.floor(raw)));
  return 3; // Default 3v3!
}

function getRoomMaxRefs(room) {
  const ts = getRoomTeamSize(room);
  const twoRefs = !(room.settings && room.settings.two_refs === false);
  return ts >= 5 && twoRefs ? 2 : 1;
}

function countRoomRoles(room, excludePeerId = -1) {
  let active = 0;
  let blueSkaters = 0;
  let blueGoalies = 0;
  let coralSkaters = 0;
  let coralGoalies = 0;
  let refs = 0;
  let specs = 0;
  for (const p of room.peers.values()) {
    if (p.peerId === excludePeerId) continue;
    if (p.team === 0) {
      active++;
      if (p.isGoalie) blueGoalies++;
      else blueSkaters++;
    } else if (p.team === 1) {
      active++;
      if (p.isGoalie) coralGoalies++;
      else coralSkaters++;
    } else if (p.team === 3) {
      active++;
      refs++;
    } else {
      specs++;
    }
  }
  return { active, blueSkaters, blueGoalies, coralSkaters, coralGoalies, refs, specs };
}

function sanitizeName(raw) {
  const cleaned = String(raw || 'Skater')
    .replace(/[^\w\s\-!.]/g, '')
    .trim()
    .slice(0, 18);
  return cleaned || 'Skater';
}

function clampInt(val, min, max, fallback) {
  const n = Number(val);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, Math.trunc(n)));
}

function sanitizeAppearance(raw, fallbackColorIndex = 0) {
  const src = raw && typeof raw === 'object' ? raw : {};
  return {
    jn: clampInt(src.jn, 1, 99, 19),
    hc: clampInt(src.hc, 0, 8, clampInt(fallbackColorIndex, 0, 8, 0)),
    ac: clampInt(src.ac, 0, 7, 1),
    ey: clampInt(src.ey, 0, 4, 0),
    bd: clampInt(src.bd, 0, 2, 1),
    tp: clampInt(src.tp, 0, 7, 2),
    sh: clampInt(src.sh, 0, 4, 0),
    gl: clampInt(src.gl, 0, 3, 0),
    sk: clampInt(src.sk, 0, 5, 0),
    lh: Boolean(src.lh),
    gp: clampInt(src.gp, 0, 4, 0),
    gm: clampInt(src.gm, 0, 4, 0),
    rh: clampInt(src.rh, 0, 3, 0),
    ra: clampInt(src.ra, 0, 3, 0),
    rw: clampInt(src.rw, 0, 2, 0),
  };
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
      isGoalie: Boolean(p.isGoalie),
      ready: Boolean(p.ready),
      inMenu: Boolean(p.inMenu),
      colorIndex: p.colorIndex,
      appearance: p.appearance || sanitizeAppearance(null, p.colorIndex),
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
    ws.missedPings = 0;
    ws._roomCode = null;
    ws._peerId = null;
    ws._voiceWindowStart = 0;
    ws._voiceWindowCount = 0;

    ws.on('pong', () => {
      ws.isAlive = true;
      ws.missedPings = 0;
    });

    ws.on('message', (rawBuf, isBinary) => {
      ws.isAlive = true;
      ws.missedPings = 0;
      if (isBinary) {
        const buf = Buffer.isBuffer(rawBuf) ? rawBuf : Buffer.from(rawBuf);
        if (buf.length < VOICE_MIN_BYTES || buf.length > VOICE_MAX_BYTES || buf[0] !== VOICE_MAGIC) {
          return;
        }
        const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
        if (!room || !ws._peerId) return;
        const now = Date.now();
        if (now - ws._voiceWindowStart >= 1000) {
          ws._voiceWindowStart = now;
          ws._voiceWindowCount = 0;
        }
        if (ws._voiceWindowCount >= VOICE_MAX_PKTS_PER_SEC) return;
        ws._voiceWindowCount++;
        const out = Buffer.from(buf);
        out.writeUInt16LE(ws._peerId & 0xffff, 1);
        for (const peer of room.peers.values()) {
          if (peer.peerId !== ws._peerId && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(out, { binary: true });
          }
        }
        return;
      }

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
          const appVersion = typeof msg.version === 'string' ? msg.version.trim().slice(0, 80) : '';
          const room = {
            code,
            hostId: 1,
            nextPeerId: 2,
            maxPlayers: MAX_PLAYERS_PER_ROOM,
            appVersion,
            inMatch: false,
            settings: typeof msg.settings === 'object' && msg.settings !== null ? msg.settings : {},
            peers: new Map(),
          };
          const hostColor = Number.isInteger(msg.colorIndex) ? Math.abs(msg.colorIndex) % 9 : 0;
          const hostAppearance = sanitizeAppearance(msg.appearance, hostColor);
          room.peers.set(1, {
            peerId: 1,
            name,
            team: 0,
            isGoalie: false,
            ready: false,
            inMenu: false,
            colorIndex: hostAppearance.hc,
            appearance: hostAppearance,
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
          const clientVersion = typeof msg.version === 'string' ? msg.version.trim().slice(0, 80) : '';
          if (room.appVersion && clientVersion !== room.appVersion) {
            safeSend(ws, {
              type: 'error',
              code: 'version_mismatch',
              message: `Version mismatch! Host is on ${room.appVersion}, you are on ${clientVersion || 'unknown'}. Please update to join.`,
            });
            return;
          }

          const peerId = room.nextPeerId++;
          const name = sanitizeName(msg.name);
          // Joining an in-progress match ALWAYS defaults to Watcher (team = 2 / Spectator)!
          // In the lobby, auto-balance to a team up to active capacity (max 14 active); overflow joins as Spectator!
          let team = 2;
          if (!room.inMatch) {
            const counts = countRoomRoles(room);
            const teamSize = getRoomTeamSize(room);
            if (counts.active < MAX_ACTIVE_PLAYERS) {
              const blueOpen = counts.blueSkaters < teamSize;
              const coralOpen = counts.coralSkaters < teamSize;
              if (blueOpen && coralOpen) {
                team = counts.blueSkaters <= counts.coralSkaters ? 0 : 1;
              } else if (blueOpen) {
                team = 0;
              } else if (coralOpen) {
                team = 1;
              }
            }
          }

          const joinColor = Number.isInteger(msg.colorIndex) ? Math.abs(msg.colorIndex) % 9 : (peerId - 1) % 9;
          const joinAppearance = sanitizeAppearance(msg.appearance, joinColor);
          room.peers.set(peerId, {
            peerId,
            name,
            team,
            isGoalie: false,
            ready: false,
            inMenu: false,
            colorIndex: joinAppearance.hc,
            appearance: joinAppearance,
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
          const reqTeam = (msg.team === 0 || msg.team === 1 || msg.team === 2 || msg.team === 3) ? msg.team : peer.team;
          const reqGoalie = (typeof msg.isGoalie === 'boolean') ? (msg.isGoalie && (reqTeam === 0 || reqTeam === 1)) : (peer.isGoalie && (reqTeam === 0 || reqTeam === 1));
          const counts = countRoomRoles(room, peer.peerId);
          const teamSize = getRoomTeamSize(room);
          const maxRefs = getRoomMaxRefs(room);
          const isHostPeer = peer.peerId === room.hostId;
          const allowOpenRef = Boolean(room.settings && room.settings.allow_open_ref === true);
          const allowMidgameTeams = !(room.settings && room.settings.allow_midgame_join_teams === false);
          let allowMove = true;
          if (reqTeam !== 2) {
            if (reqTeam === 3 && !allowOpenRef && !isHostPeer) allowMove = false;
            else if (room.inMatch && (reqTeam === 0 || reqTeam === 1) && !allowMidgameTeams && !isHostPeer) allowMove = false;
            else if (counts.active >= MAX_ACTIVE_PLAYERS) allowMove = false;
            else if (reqTeam === 3 && counts.refs >= maxRefs) allowMove = false;
            else if (reqTeam === 0 && reqGoalie && counts.blueGoalies >= 1) allowMove = false;
            else if (reqTeam === 0 && !reqGoalie && counts.blueSkaters >= teamSize) allowMove = false;
            else if (reqTeam === 1 && reqGoalie && counts.coralGoalies >= 1) allowMove = false;
            else if (reqTeam === 1 && !reqGoalie && counts.coralSkaters >= teamSize) allowMove = false;
          }
          if (allowMove) {
            peer.team = reqTeam;
            peer.isGoalie = reqGoalie;
          }
          if (typeof msg.ready === 'boolean') peer.ready = msg.ready;
          if (typeof msg.inMenu === 'boolean') peer.inMenu = msg.inMenu;
          if (Number.isInteger(msg.colorIndex)) peer.colorIndex = Math.abs(msg.colorIndex) % 9;
          if (msg.appearance && typeof msg.appearance === 'object') {
            peer.appearance = sanitizeAppearance(msg.appearance, peer.colorIndex);
            peer.colorIndex = peer.appearance.hc;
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

        case 'assign_ref': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room || ws._peerId !== room.hostId) return;
          const targetId = Number(msg.targetPeerId);
          const assign = Boolean(msg.assign);
          const targetPeer = room.peers.get(targetId);
          if (!targetPeer) return;
          if (assign) {
            const counts = countRoomRoles(room, targetId);
            const maxRefs = getRoomMaxRefs(room);
            if (counts.active >= MAX_ACTIVE_PLAYERS || counts.refs >= maxRefs) return;
            targetPeer.team = 3;
            targetPeer.isGoalie = false;
          } else {
            targetPeer.team = 2;
            targetPeer.isGoalie = false;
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

        case 'update_settings': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room || ws._peerId !== room.hostId) return;
          if (typeof msg.settings === 'object' && msg.settings !== null) {
            room.settings = msg.settings;
          }
          if (typeof msg.inMatch === 'boolean') {
            const wasInMatch = Boolean(room.inMatch);
            room.inMatch = msg.inMatch;
            if (wasInMatch && !room.inMatch) {
              for (const p of room.peers.values()) {
                p.ready = false;
                p.inMenu = false;
              }
            }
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

        case 'close_room': {
          const room = ws._roomCode ? rooms.get(ws._roomCode) : null;
          if (!room || ws._peerId !== room.hostId) return;
          const reason = typeof msg.reason === 'string' && msg.reason.trim() ? msg.reason.trim() : 'Host closed the match.';
          const peersSnapshot = Array.from(room.peers.values());
          rooms.delete(room.code);
          for (const peer of peersSnapshot) {
            peer.ws._roomCode = null;
            peer.ws._peerId = null;
            if (peer.peerId !== room.hostId) {
              safeSend(peer.ws, { type: 'room_closed', reason });
            }
          }
          safeSend(ws, { type: 'left_room' });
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
        ws.missedPings = (ws.missedPings || 0) + 1;
        if (ws.missedPings >= MAX_MISSED_HEARTBEATS) {
          removePeer(ws);
          ws.terminate();
          continue;
        }
      } else {
        ws.missedPings = 0;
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
