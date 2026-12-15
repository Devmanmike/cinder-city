
const U = 'wss://cinder-city-relay.howstreamy.workers.dev/ws';
const open = (q) => new Promise((res) => { const ws = new WebSocket(U + q); const msgs = []; ws.onmessage = (e) => msgs.push(JSON.parse(e.data)); ws.onopen = () => res({ ws, msgs }); ws.onerror = (e) => res({ ws, msgs, err: String(e.message||e.type) }); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const a = await open('?mode=create&name=Alice'); await sleep(800);
const code = a.msgs[0]?.code; console.log('A got', JSON.stringify(a.msgs[0]));
const b = await open("?mode=join&room=" + code + "&name=Bob"); console.log("B err", b.err, b.ws.readyState); await sleep(2000);
console.log('B got', JSON.stringify(b.msgs));
a.ws.send(JSON.stringify({ t: 'p', x: 1 })); await sleep(600);
console.log('B after A send', JSON.stringify(b.msgs.slice(-1)));
console.log('A msgs', JSON.stringify(a.msgs));
a.ws.close(); await sleep(1000);
console.log('B after A leave', JSON.stringify(b.msgs.slice(-2)));
const c = await open('?mode=join&room=ZZZZ&name=C'); await sleep(800); console.log('C', JSON.stringify(c.msgs));
process.exit(0);
