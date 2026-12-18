import { Hono } from 'hono';
import { cors } from 'hono/cors';
import type { Env, Role, User } from './types';
import { acceptJob, checkout, createOrder, deliver, getOrder, HttpError, payRider, refund, serialize, syncOrder } from './orders';

export { Hub } from './hub';

type Vars = { user: User };
const app = new Hono<{ Bindings: Env; Variables: Vars }>();

const corsMw = cors({ origin: '*', allowHeaders: ['content-type', 'authorization'], allowMethods: ['GET', 'POST', 'OPTIONS'] });
// CORS must not touch the WebSocket upgrade (a 101 response can't be rewritten).
app.use('/api/*', (c, next) => (c.req.path === '/api/ws' ? next() : corsMw(c, next)));

app.onError((err, c) => {
  if (err instanceof HttpError) return c.json({ error: err.message }, err.status as any);
  console.error(err);
  return c.json({ error: 'Something went wrong. Please try again.' }, 500);
});

/* ----------------------------------------------------------------- auth */

async function userFromToken(env: Env, token: string | null | undefined) {
  if (!token) return null;
  return env.DB.prepare('SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token = ?').bind(token).first<User>();
}

const requireUser = async (c: any, next: any) => {
  const h = c.req.header('authorization') ?? '';
  const user = await userFromToken(c.env, h.startsWith('Bearer ') ? h.slice(7) : null);
  if (!user) return c.json({ error: 'Please sign in again' }, 401);
  c.set('user', user);
  await next();
};

function normalizePhone(p: string) {
  const d = p.replace(/[^\d+]/g, '');
  if (/^0\d{10}$/.test(d)) return '+234' + d.slice(1);
  if (/^234\d{10}$/.test(d)) return '+' + d;
  return d;
}

// Hackathon sign-in: name + phone + role. Add OTP (e.g. Termii) before a real launch.
app.post('/api/auth', async (c) => {
  const b = await c.req.json().catch(() => ({}));
  const name = String(b.name ?? '').trim();
  const phone = normalizePhone(String(b.phone ?? ''));
  const role = String(b.role ?? '') as Role;
  if (!name) throw new HttpError(400, 'Enter your name');
  if (!/^\+?\d{10,15}$/.test(phone)) throw new HttpError(400, 'Enter a valid phone number');
  if (!['buyer', 'vendor', 'rider'].includes(role)) throw new HttpError(400, 'Choose buyer, vendor or rider');

  let user = await c.env.DB.prepare('SELECT * FROM users WHERE phone = ?').bind(phone).first<User>();
  if (!user) {
    user = { id: crypto.randomUUID(), name, phone, role, created_at: Date.now() };
    await c.env.DB.prepare('INSERT INTO users (id, name, phone, role, created_at) VALUES (?,?,?,?,?)').bind(user.id, name, phone, role, user.created_at).run();
  } else if (user.role !== role || user.name !== name) {
    await c.env.DB.prepare('UPDATE users SET name = ?, role = ? WHERE id = ?').bind(name, role, user.id).run();
    user = { ...user, name, role };
  }
  const token = crypto.randomUUID() + crypto.randomUUID().replace(/-/g, '');
  await c.env.DB.prepare('INSERT INTO sessions (token, user_id, created_at) VALUES (?,?,?)').bind(token, user.id, Date.now()).run();
  return c.json({ token, user });
});

app.get('/api/me', requireUser, (c) => c.json({ user: c.get('user') }));

app.get('/api/config', (c) =>
  c.json({ fiberMode: c.env.FIBER_MODE, currency: c.env.FIBER_CURRENCY, ngnPerCkb: Number(c.env.NGN_PER_CKB), holdSeconds: Number(c.env.HOLD_SECONDS) }),
);

app.get('/api/health', (c) => c.json({ ok: true, fiberMode: c.env.FIBER_MODE }));

/* --------------------------------------------------------------- orders */

app.get('/api/orders', requireUser, async (c) => {
  const u = c.get('user');
  const scope = c.req.query('scope');
  let rows;
  if (u.role === 'vendor') {
    rows = await c.env.DB.prepare('SELECT * FROM orders WHERE vendor_id = ? ORDER BY created_at DESC LIMIT 100').bind(u.id).all();
  } else if (u.role === 'buyer') {
    rows = await c.env.DB.prepare('SELECT * FROM orders WHERE buyer_id = ? ORDER BY created_at DESC LIMIT 100').bind(u.id).all();
  } else if (scope === 'available') {
    rows = await c.env.DB.prepare("SELECT * FROM orders WHERE status = 'locked' AND rider_id IS NULL ORDER BY locked_at DESC LIMIT 50").all();
  } else {
    rows = await c.env.DB.prepare('SELECT * FROM orders WHERE rider_id = ? ORDER BY updated_at DESC LIMIT 100').bind(u.id).all();
  }
  const orders = await Promise.all((rows.results ?? []).map((o) => serialize(c.env, o)));
  return c.json({ orders });
});

app.get('/api/vendor/summary', requireUser, async (c) => {
  const u = c.get('user');
  if (u.role !== 'vendor') throw new HttpError(403, 'Vendors only');
  const r = await c.env.DB.prepare(
    `SELECT
       COALESCE(SUM(CASE WHEN status = 'paid' THEN amount_ngn END), 0) AS earned,
       COALESCE(SUM(CASE WHEN status = 'locked' THEN amount_ngn END), 0) AS locked,
       COALESCE(SUM(CASE WHEN status = 'locked' THEN 1 END), 0) AS locked_count,
       COALESCE(SUM(CASE WHEN status = 'paid' THEN 1 END), 0) AS delivered,
       COALESCE(SUM(CASE WHEN status = 'refunded' THEN 1 END), 0) AS refunded
     FROM orders WHERE vendor_id = ?`,
  ).bind(u.id).first<any>();
  return c.json({ earnedNgn: r.earned, lockedNgn: r.locked, lockedCount: r.locked_count, delivered: r.delivered, refunded: r.refunded });
});

app.post('/api/orders', requireUser, async (c) => {
  const o = await createOrder(c.env, c.get('user'), await c.req.json().catch(() => ({})));
  return c.json({ order: await serialize(c.env, o) }, 201);
});

app.get('/api/orders/:id', requireUser, async (c) => {
  const id = c.req.param('id');
  if (c.req.query('sync') === '1') await syncOrder(c.env, (await getOrder(c.env, id)).id);
  return c.json({ order: await serialize(c.env, await getOrder(c.env, id)) });
});

app.get('/api/orders/:id/events', requireUser, async (c) => {
  const o = await getOrder(c.env, c.req.param('id'));
  const r = await c.env.DB.prepare('SELECT type, detail, created_at AS at FROM events WHERE order_id = ? ORDER BY id').bind(o.id).all();
  return c.json({ events: r.results });
});

app.post('/api/orders/:id/checkout', requireUser, async (c) => {
  const o = await checkout(c.env, c.get('user'), c.req.param('id'), await c.req.json().catch(() => ({})));
  return c.json({ order: await serialize(c.env, o) });
});

app.post('/api/orders/:id/accept', requireUser, async (c) => {
  const o = await acceptJob(c.env, c.get('user'), c.req.param('id'));
  return c.json({ order: await serialize(c.env, o) });
});

app.post('/api/orders/:id/deliver', requireUser, async (c) => {
  const o = await deliver(c.env, c.get('user'), c.req.param('id'), await c.req.json().catch(() => ({})));
  return c.json({ order: await serialize(c.env, o) });
});

app.post('/api/orders/:id/refuse', requireUser, async (c) => {
  const o = await refund(c.env, c.get('user'), c.req.param('id'));
  return c.json({ order: await serialize(c.env, o) });
});

app.post('/api/orders/:id/pay-rider', requireUser, async (c) => {
  const o = await getOrder(c.env, c.req.param('id'));
  const u = c.get('user');
  if (u.id !== o.vendor_id && u.id !== o.rider_id) throw new HttpError(403, 'Not your order');
  return c.json({ order: await serialize(c.env, await payRider(c.env, o.id)) });
});

/* ------------------------------------------------------------ websockets */
// ws(s)://host/api/ws?token=...&room=order:<id> | me | riders
app.get('/api/ws', async (c) => {
  if (c.req.header('Upgrade') !== 'websocket') return c.json({ error: 'Expected a WebSocket' }, 426);
  const user = await userFromToken(c.env, c.req.query('token'));
  if (!user) return c.json({ error: 'Please sign in again' }, 401);
  const want = c.req.query('room') ?? 'me';
  let room: string;
  if (want === 'me') room = `user:${user.id}`;
  else if (want === 'riders' && user.role === 'rider') room = 'riders';
  else if (want.startsWith('order:')) room = `order:${(await getOrder(c.env, want.slice(6))).id}`;
  else throw new HttpError(400, 'Unknown room');
  return c.env.HUB.get(c.env.HUB.idFromName(room)).fetch(c.req.raw);
});

/* ----------------------------------------------------------- web (static) */

app.all('/api/*', (c) => c.json({ error: 'Not found' }, 404));

app.get('/app', (c) => c.redirect('/app/', 301));

// Link previews need absolute URLs: rewrite the landing page's og/twitter tags for this domain.
function withAbsolutePreviews(res: Response, origin: string): Response {
  const abs = (v: string | null) => (v && v.startsWith('/') ? origin + v : v);
  const fix = { element(el: Element) { const v = el.getAttribute('content'); const a = abs(v); if (a && a !== v) el.setAttribute('content', a); } };
  return new HTMLRewriter()
    .on('meta[property="og:image"]', fix)
    .on('meta[property="og:url"]', fix)
    .on('meta[name="twitter:image"]', fix)
    .transform(res);
}

app.all('*', async (c) => {
  if (c.req.path === '/' || c.req.path === '/index.html') {
    const page = await c.env.ASSETS.fetch(c.req.raw);
    const ct = page.headers.get('content-type') ?? '';
    return ct.includes('text/html') ? withAbsolutePreviews(page, new URL(c.req.url).origin) : page;
  }
  const res = await c.env.ASSETS.fetch(c.req.raw);
  if (res.status === 404 && c.req.path.startsWith('/app/')) {
    // Single-page app fallback for the Flutter build.
    return c.env.ASSETS.fetch(new Request(new URL('/app/index.html', c.req.url), c.req.raw));
  }
  return res;
});

export default app;
