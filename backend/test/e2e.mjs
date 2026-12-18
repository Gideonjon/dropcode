// End-to-end: vendor creates an order, buyer pays (locks), rider scans code, vendor paid, rider paid.
// Second order: buyer refuses -> refunded. Also checks wrong codes and live WebSocket updates.
import crypto from 'node:crypto';
const BASE = process.env.BASE ?? 'http://127.0.0.1:8787';
const ok = (c, m) => { if (!c) { console.error('FAIL:', m); process.exit(1); } console.log('  ✓', m); };
async function api(path, { token, method = 'GET', body } = {}) {
  const r = await fetch(BASE + path, { method, headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const j = await r.json(); return { status: r.status, ...j };
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const secret = () => { const p = '0x' + crypto.randomBytes(32).toString('hex'); return { p, h: '0x' + crypto.createHash('sha256').update(Buffer.from(p.slice(2), 'hex')).digest('hex') }; };
async function waitStatus(token, id, want, ms = 15000) {
  const end = Date.now() + ms;
  while (Date.now() < end) { const r = await api(`/api/orders/${id}`, { token }); if (r.order.status === want) return r.order; await sleep(400); }
  throw new Error(`timeout waiting for ${want}`);
}

const run = Date.now() % 100000;
console.log('Health'); const h = await api('/api/health'); ok(h.ok, `server up (fiber mode: ${h.fiberMode})`);

console.log('Sign in');
const V = await api('/api/auth', { method: 'POST', body: { name: 'Adunni Styles', phone: `0803${String(run).padStart(7, '0')}`, role: 'vendor' } });
const B = await api('/api/auth', { method: 'POST', body: { name: 'Tolu A.', phone: `0805${String(run).padStart(7, '0')}`, role: 'buyer' } });
const R = await api('/api/auth', { method: 'POST', body: { name: 'Emeka O.', phone: `0807${String(run).padStart(7, '0')}`, role: 'rider' } });
ok(V.token && B.token && R.token, 'vendor, buyer and rider signed in');
const bad = await api('/api/auth', { method: 'POST', body: { name: 'x', phone: '12', role: 'buyer' } });
ok(bad.status === 400, 'rejects a bad phone number');

console.log('Vendor creates order');
const c1 = await api('/api/orders', { token: V.token, method: 'POST', body: { item: 'Ankara two-piece, size M', amountNgn: 24500, deliveryFeeNgn: 1500, address: '12 Herbert Macaulay Way, Yaba' } });
ok(c1.status === 201 && c1.order.status === 'draft', `order ${c1.order.code} created as draft`);
ok(c1.order.totalNgn === 26000, 'total is ₦26,000');
const forbidden = await api('/api/orders', { token: B.token, method: 'POST', body: { item: 'x', amountNgn: 500 } });
ok(forbidden.status === 403, 'buyers cannot create orders');

console.log('WebSocket live updates');
const wsUrl = BASE.replace('http', 'ws') + `/api/ws?token=${V.token}&room=me`;
const ws = new WebSocket(wsUrl); const seen = [];
ws.onmessage = (e) => { try { const m = JSON.parse(e.data); if (m.type === 'order') seen.push(m.order.status); } catch {} };
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
ok(true, 'vendor connected to live updates');

console.log('Buyer pays and locks');
const s1 = secret();
const badHash = await api(`/api/orders/${c1.order.id}/checkout`, { token: B.token, method: 'POST', body: { paymentHash: '0x1234' } });
ok(badHash.status === 400, 'rejects an invalid payment hash');
const pay = await api(`/api/orders/${c1.order.code}/checkout`, { token: B.token, method: 'POST', body: { paymentHash: s1.h } });
ok(pay.status === 200 && pay.order.status === 'awaiting_payment', 'payment sent (looked up by code)');
const locked = await waitStatus(B.token, c1.order.id, 'locked');
ok(locked.lockedAt, 'money is locked (invoice Received)');
const again = await api(`/api/orders/${c1.order.id}/checkout`, { token: B.token, method: 'POST', body: { paymentHash: secret().h } });
ok(again.status === 409, 'cannot pay twice');

console.log('Rider takes the job');
const avail = await api('/api/orders?scope=available', { token: R.token });
ok(avail.orders.some((o) => o.id === c1.order.id), 'order shows in riders’ available jobs');
const acc = await api(`/api/orders/${c1.order.id}/accept`, { token: R.token, method: 'POST' });
ok(acc.order.rider?.name === 'Emeka O.', 'rider assigned');

console.log('Rider scans the code');
const wrong = await api(`/api/orders/${c1.order.id}/deliver`, { token: R.token, method: 'POST', body: { preimage: secret().p } });
ok(wrong.status === 400 && /Wrong code/.test(wrong.error), 'wrong code is rejected, money stays locked');
const vendorTry = await api(`/api/orders/${c1.order.id}/deliver`, { token: V.token, method: 'POST', body: { preimage: s1.p } });
ok(vendorTry.status === 403, 'vendor cannot release the money');
const del = await api(`/api/orders/${c1.order.id}/deliver`, { token: R.token, method: 'POST', body: { preimage: s1.p } });
ok(del.status === 200 && del.order.status === 'paid', 'correct code releases payment: vendor paid');
ok(del.order.riderPaid === true, 'rider’s ₦1,500 fee paid instantly');
const sum = await api('/api/vendor/summary', { token: V.token });
ok(sum.earnedNgn >= 24500, `vendor dashboard shows earnings (₦${sum.earnedNgn})`);

console.log('Second order: buyer refuses');
const c2 = await api('/api/orders', { token: V.token, method: 'POST', body: { item: 'Aso-oke gele, wine', amountNgn: 38000, deliveryFeeNgn: 1500 } });
const s2 = secret();
await api(`/api/orders/${c2.order.id}/checkout`, { token: B.token, method: 'POST', body: { paymentHash: s2.h } });
await waitStatus(B.token, c2.order.id, 'locked');
const ref = await api(`/api/orders/${c2.order.id}/refuse`, { token: B.token, method: 'POST' });
ok(ref.order.status === 'refunded', 'refused order refunded to buyer');
const late = await api(`/api/orders/${c2.order.id}/deliver`, { token: R.token, method: 'POST', body: { preimage: s2.p } });
ok(late.status === 409, 'a refunded order cannot be released later');

const ev = await api(`/api/orders/${c1.order.id}/events`, { token: V.token });
ok(ev.events.map((e) => e.type).join(',').includes('locked,rider_assigned,paid'), 'event history recorded');

await sleep(500); ws.close();
ok(seen.includes('locked') && seen.includes('paid') && seen.includes('refunded'), `live updates received: ${[...new Set(seen)].join(' → ')}`);
console.log('\nAll checks passed.'); process.exit(0);
