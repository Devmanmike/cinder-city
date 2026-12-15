// Cinder City co-op relay: one Durable Object per 4-letter room code.
// Clients send JSON objects; the room forwards them to everyone else as {"f": senderId, "m": payload}.
// The room also announces welcome / join / leave / host-change events. Game logic stays in the clients
// (the room host runs the enemies), so this Worker stays tiny.
const CODE_CH = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
const MAXP = 6;
const MAX_MSG = 32768;
const randCode = (n) => { const b = new Uint8Array(n); crypto.getRandomValues(b); return [...b].map((x) => CODE_CH[x % CODE_CH.length]).join(''); };
function cleanName(raw) {
  let s = String(raw || '').normalize('NFC').replace(/[^\p{L}\p{N} _.\-]/gu, '').replace(/\s+/g, ' ').trim();
  s = [...s].slice(0, 16).join('').trim();
  return s || 'Ashen';
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/health') return Response.json({ ok: true });
    if (url.pathname !== '/ws') return new Response('Cinder City co-op relay. Play at https://devmanmike.github.io/cinder-city/', { headers: { 'content-type': 'text/plain' } });
    if (request.headers.get('Upgrade') !== 'websocket') return new Response('Expected WebSocket', { status: 426 });
    const origin = request.headers.get('Origin');
    if (origin) {
      const allowed = String(env.ALLOWED_ORIGINS || '').split(',').map((s) => s.trim()).filter(Boolean);
      const local = /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);
      if (!local && !allowed.includes(origin)) return new Response('Origin not allowed', { status: 403 });
    }
    const mode = url.searchParams.get('mode');
    const name = cleanName(url.searchParams.get('name'));
    const fwd = (code) => {
      const h = new Headers(request.headers);
      h.set('x-mode', mode); h.set('x-code', code); h.set('x-name', encodeURIComponent(name));
      return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(request.url, { headers: h }));
    };
    if (mode === 'join') {
      const code = String(url.searchParams.get('room') || '').toUpperCase();
      if (!/^[A-Z]{4}$/.test(code)) return new Response('Bad code', { status: 400 });
      return fwd(code);
    }
    if (mode === 'create') {
      for (let i = 0; i < 8; i++) {
        const res = await fwd(randCode(4));
        if (res.status !== 409) return res;
      }
      return new Response('Busy', { status: 503 });
    }
    return new Response('Bad mode', { status: 400 });
  },
};

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.peers = new Map(); // id -> { ws, name, n, windowStart }
    this.nextId = 1;
    this.host = 0;
    this.code = '';
  }

  async fetch(request) {
    const mode = request.headers.get('x-mode');
    const code = request.headers.get('x-code');
    const name = decodeURIComponent(request.headers.get('x-name') || 'Ashen');
    if (mode === 'create' && this.peers.size > 0) return new Response('taken', { status: 409 });
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();
    let err = '';
    if (mode === 'join' && this.peers.size === 0) err = 'Room ' + code + ' not found. Check the code or host a new room.';
    else if (this.peers.size >= MAXP) err = 'Room ' + code + ' is full (' + MAXP + ' players).';
    if (err) {
      server.send(JSON.stringify({ t: 'error', msg: err }));
      server.close(4000, err.slice(0, 100));
      return new Response(null, { status: 101, webSocket: client });
    }
    this.code = code;
    const id = this.nextId++;
    if (!this.host || !this.peers.has(this.host)) this.host = id;
    const peer = { ws: server, name, n: 0, windowStart: Date.now() };
    this.peers.set(id, peer);
    server.send(JSON.stringify({ t: 'welcome', id, host: this.host, code, peers: [...this.peers.keys()].filter((p) => p !== id) }));
    this.broadcast(JSON.stringify({ t: 'join', id, name }), id);
    server.addEventListener('message', (ev) => this.onMessage(id, ev.data));
    const gone = () => this.leave(id);
    server.addEventListener('close', gone);
    server.addEventListener('error', gone);
    return new Response(null, { status: 101, webSocket: client });
  }

  onMessage(id, data) {
    const peer = this.peers.get(id);
    if (!peer || typeof data !== 'string' || data.length > MAX_MSG) return;
    const now = Date.now();
    if (now - peer.windowStart > 1000) { peer.windowStart = now; peer.n = 0; }
    if (++peer.n > 80) return; // simple flood guard
    let obj;
    try { obj = JSON.parse(data); } catch { return; }
    if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return;
    const out = JSON.stringify({ f: id, m: obj });
    if (typeof obj.to === 'number') {
      const target = this.peers.get(obj.to);
      if (target) this.safeSend(target.ws, out);
      return;
    }
    this.broadcast(out, id);
  }

  leave(id) {
    const peer = this.peers.get(id);
    if (!peer) return;
    this.peers.delete(id);
    try { peer.ws.close(1000, 'bye'); } catch {}
    this.broadcast(JSON.stringify({ t: 'leave', id, name: peer.name }), id);
    if (id === this.host) {
      const ids = [...this.peers.keys()].sort((a, b) => a - b);
      this.host = ids.length ? ids[0] : 0;
      if (this.host) this.broadcast(JSON.stringify({ t: 'host', id: this.host }), 0);
    }
  }

  broadcast(msg, except) {
    for (const [pid, p] of this.peers) if (pid !== except) this.safeSend(p.ws, msg);
  }

  safeSend(ws, msg) { try { ws.send(msg); } catch {} }
}
