import type { Env, OrderStatus, User } from './types';
import { fiberFor, FiberError, sha256Hex } from './fiber';

export class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const now = () => Date.now();
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

export function ngnToShannons(env: Env, ngn: number): bigint {
  const rate = Number(env.NGN_PER_CKB || '25');
  // 1 CKB = 100,000,000 shannons
  return BigInt(Math.max(1, Math.round((ngn / rate) * 1e8)));
}

export async function getOrder(env: Env, id: string) {
  const o = await env.DB.prepare('SELECT * FROM orders WHERE id = ? OR code = ?').bind(id, id.toUpperCase()).first<any>();
  if (!o) throw new HttpError(404, 'Order not found');
  return o;
}

async function userBrief(env: Env, id: string | null) {
  if (!id) return null;
  const u = await env.DB.prepare('SELECT id, name, phone, role FROM users WHERE id = ?').bind(id).first<any>();
  return u ? { id: u.id, name: u.name, phone: u.phone } : null;
}

export async function serialize(env: Env, o: any) {
  const [vendor, buyer, rider] = await Promise.all([userBrief(env, o.vendor_id), userBrief(env, o.buyer_id), userBrief(env, o.rider_id)]);
  const base = env.APP_URL || '';
  return {
    id: o.id,
    code: o.code,
    item: o.item,
    note: o.note,
    address: o.address,
    amountNgn: o.amount_ngn,
    deliveryFeeNgn: o.delivery_fee_ngn,
    totalNgn: o.amount_ngn + o.delivery_fee_ngn,
    amountCkb: Number(BigInt(o.amount_shannons)) / 1e8,
    status: o.status as OrderStatus,
    paymentHash: o.payment_hash,
    riderPaid: !!o.rider_paid,
    lastError: o.last_error,
    vendor,
    buyer,
    rider,
    shareUrl: `${base}/app/#/o/${o.id}`,
    createdAt: o.created_at,
    lockedAt: o.locked_at,
    paidAt: o.paid_at,
    refundedAt: o.refunded_at,
    expiresAt: o.expires_at,
  };
}

async function logEvent(env: Env, orderId: string, type: string, detail?: string) {
  await env.DB.prepare('INSERT INTO events (order_id, type, detail, created_at) VALUES (?,?,?,?)').bind(orderId, type, detail ?? null, now()).run();
}

async function setStatus(env: Env, o: any, status: OrderStatus, extra: Record<string, unknown> = {}) {
  const fields: Record<string, unknown> = { status, updated_at: now(), ...extra };
  const keys = Object.keys(fields);
  await env.DB.prepare(`UPDATE orders SET ${keys.map((k) => `${k} = ?`).join(', ')} WHERE id = ?`)
    .bind(...keys.map((k) => fields[k] as any), o.id)
    .run();
  await logEvent(env, o.id, status, typeof extra.last_error === 'string' ? (extra.last_error as string) : undefined);
}

/* ---------------------------------------------------------- live updates */

export async function notify(env: Env, orderId: string) {
  const o = await getOrder(env, orderId);
  const payload = JSON.stringify({ type: 'order', order: await serialize(env, o) });
  const rooms = [`order:${o.id}`, `user:${o.vendor_id}`];
  if (o.buyer_id) rooms.push(`user:${o.buyer_id}`);
  if (o.rider_id) rooms.push(`user:${o.rider_id}`);
  if (o.status === 'locked' && !o.rider_id) rooms.push('riders');
  await Promise.all(
    rooms.map((room) =>
      env.HUB.get(env.HUB.idFromName(room))
        .fetch('https://hub/broadcast', { method: 'POST', body: payload })
        .catch(() => undefined),
    ),
  );
}

export async function watch(env: Env, orderId: string) {
  // Ask the order's room to poll Fiber until the payment settles into a final state.
  await env.HUB.get(env.HUB.idFromName(`order:${orderId}`))
    .fetch('https://hub/watch', { method: 'POST', body: orderId })
    .catch(() => undefined);
}

/** Pull the latest invoice state from Fiber. Returns true while the order still needs watching. */
export async function syncOrder(env: Env, orderId: string): Promise<boolean> {
  const o = await getOrder(env, orderId);
  if (!o.payment_hash || !['awaiting_payment', 'locked'].includes(o.status)) return false;
  const fiber = fiberFor(env);
  let st;
  try {
    st = await fiber.getInvoiceStatus('vendor', o.payment_hash);
  } catch (e) {
    return true; // node briefly unreachable: keep watching
  }
  let changed = false;
  if (o.status === 'awaiting_payment' && st === 'Received') {
    await setStatus(env, o, 'locked', { locked_at: now() });
    changed = true;
  } else if (st === 'Expired' || st === 'Cancelled') {
    await setStatus(env, o, o.status === 'awaiting_payment' ? 'expired' : 'refunded', { refunded_at: now() });
    changed = true;
  } else if (st === 'Paid' && o.status !== 'paid') {
    await setStatus(env, o, 'paid', { paid_at: now() });
    changed = true;
  }
  if (changed) await notify(env, o.id);
  const fresh = await getOrder(env, orderId);
  return ['awaiting_payment', 'locked'].includes(fresh.status);
}

/* ----------------------------------------------------------- the flow */

function makeCode() {
  const n = new Uint32Array(1);
  crypto.getRandomValues(n);
  return 'DC-' + String(10000 + (n[0] % 90000));
}

export async function createOrder(env: Env, vendor: User, body: any) {
  if (vendor.role !== 'vendor') throw new HttpError(403, 'Only vendors can create orders');
  const item = String(body.item ?? '').trim();
  const amountNgn = Math.round(Number(body.amountNgn));
  const feeNgn = Math.round(Number(body.deliveryFeeNgn ?? 0));
  if (!item) throw new HttpError(400, 'Item name is required');
  if (!Number.isFinite(amountNgn) || amountNgn < 100) throw new HttpError(400, 'Amount must be at least ₦100');
  if (!Number.isFinite(feeNgn) || feeNgn < 0) throw new HttpError(400, 'Delivery fee is invalid');
  const id = crypto.randomUUID();
  let code = makeCode();
  for (let i = 0; i < 5 && (await env.DB.prepare('SELECT 1 FROM orders WHERE code = ?').bind(code).first()); i++) code = makeCode();
  const t = now();
  await env.DB.prepare(
    `INSERT INTO orders (id, code, vendor_id, item, note, address, amount_ngn, delivery_fee_ngn, amount_shannons, fee_shannons, status, created_at, updated_at)
     VALUES (?,?,?,?,?,?,?,?,?,?, 'draft', ?, ?)`,
  )
    .bind(id, code, vendor.id, item, body.note ?? null, body.address ?? null, amountNgn, feeNgn,
      ngnToShannons(env, amountNgn + feeNgn).toString(), ngnToShannons(env, feeNgn).toString(), t, t)
    .run();
  await logEvent(env, id, 'created');
  return getOrder(env, id);
}

/** Buyer pays: the vendor node issues a hold invoice for the buyer's hash, the buyer node pays it. */
export async function checkout(env: Env, buyer: User, orderId: string, body: any) {
  if (buyer.role !== 'buyer') throw new HttpError(403, 'Only buyers can pay for orders');
  const o = await getOrder(env, orderId);
  if (o.status !== 'draft') throw new HttpError(409, `This order is already ${o.status.replace('_', ' ')}`);
  if (o.buyer_id && o.buyer_id !== buyer.id) throw new HttpError(403, 'Another buyer is paying for this order');
  const paymentHash = String(body.paymentHash ?? '').toLowerCase();
  if (!/^0x[0-9a-f]{64}$/.test(paymentHash)) throw new HttpError(400, 'paymentHash must be the SHA-256 of your secret (0x + 64 hex)');
  const used = await env.DB.prepare('SELECT 1 FROM orders WHERE payment_hash = ?').bind(paymentHash).first();
  if (used) throw new HttpError(409, 'That code was already used. Generate a new one.');

  const holdSeconds = Number(env.HOLD_SECONDS || '86400');
  const fiber = fiberFor(env);
  const amount = BigInt(o.amount_shannons);
  const address = body.address ? String(body.address) : o.address;

  let invoiceAddress: string;
  try {
    ({ invoiceAddress } = await fiber.newHoldInvoice('vendor', {
      amountShannons: amount,
      paymentHash,
      description: `${o.code} · ${o.item}`.slice(0, 120),
      holdSeconds,
    }));
  } catch (e) {
    throw new HttpError(502, `Could not create the locked invoice: ${(e as Error).message}`);
  }

  await setStatus(env, o, 'awaiting_payment', {
    buyer_id: buyer.id,
    address,
    payment_hash: paymentHash,
    invoice_address: invoiceAddress,
    expires_at: now() + holdSeconds * 1000,
    last_error: null,
  });

  try {
    await fiber.sendPayment('buyer', invoiceAddress);
  } catch (e) {
    const msg = (e as Error).message;
    await fiber.cancelInvoice('vendor', paymentHash).catch(() => undefined);
    await setStatus(env, o, 'draft', { payment_hash: null, invoice_address: null, expires_at: null, last_error: `Payment failed: ${msg}` });
    await notify(env, o.id);
    throw new HttpError(502, `Payment failed: ${msg}`);
  }

  await notify(env, o.id);
  await watch(env, o.id);
  return getOrder(env, o.id);
}

export async function acceptJob(env: Env, rider: User, orderId: string) {
  if (rider.role !== 'rider') throw new HttpError(403, 'Only riders can take deliveries');
  const o = await getOrder(env, orderId);
  if (o.status !== 'locked') throw new HttpError(409, 'Only paid, locked orders can be delivered');
  if (o.rider_id && o.rider_id !== rider.id) throw new HttpError(409, 'Another rider already took this delivery');
  await env.DB.prepare('UPDATE orders SET rider_id = ?, updated_at = ? WHERE id = ?').bind(rider.id, now(), o.id).run();
  await logEvent(env, o.id, 'rider_assigned', rider.name);
  await notify(env, o.id);
  return getOrder(env, o.id);
}

/** Rider scans the buyer's code: release the money to the vendor, then pay the rider's fee. */
export async function deliver(env: Env, rider: User, orderId: string, body: any) {
  if (rider.role !== 'rider') throw new HttpError(403, 'Only riders can confirm deliveries');
  let o = await getOrder(env, orderId);
  if (o.status === 'awaiting_payment') {
    await syncOrder(env, o.id);
    o = await getOrder(env, orderId);
  }
  if (o.status !== 'locked') throw new HttpError(409, `This order is ${o.status.replace('_', ' ')}, not waiting for delivery`);
  if (o.rider_id && o.rider_id !== rider.id) throw new HttpError(403, 'This delivery belongs to another rider');

  const raw = String(body.preimage ?? '').trim().toLowerCase();
  const preimage = raw.startsWith('0x') ? raw : '0x' + raw;
  let hash: string;
  try {
    hash = await sha256Hex(preimage);
  } catch {
    throw new HttpError(400, 'That is not a valid DropCode');
  }
  if (hash !== o.payment_hash) throw new HttpError(400, 'Wrong code for this order');

  if (!o.rider_id) await env.DB.prepare('UPDATE orders SET rider_id = ? WHERE id = ?').bind(rider.id, o.id).run();

  const fiber = fiberFor(env);
  try {
    await fiber.settleInvoice('vendor', o.payment_hash, preimage);
  } catch (e) {
    throw new HttpError(502, `Could not release the payment: ${(e as Error).message}`);
  }
  for (let i = 0; i < 20; i++) {
    const st = await fiber.getInvoiceStatus('vendor', o.payment_hash).catch(() => 'Received');
    if (st === 'Paid') break;
    await sleep(500);
  }
  await setStatus(env, o, 'paid', { paid_at: now(), rider_id: o.rider_id ?? rider.id });
  await notify(env, o.id);

  await payRider(env, o.id).catch(() => undefined);
  return getOrder(env, o.id);
}

/** The vendor node pays the rider's delivery fee as a second, instant Fiber payment. */
export async function payRider(env: Env, orderId: string) {
  const o = await getOrder(env, orderId);
  if (o.status !== 'paid' || o.rider_paid || !o.rider_id) return o;
  const fee = BigInt(o.fee_shannons);
  if (o.delivery_fee_ngn <= 0 || fee <= 0n) {
    await env.DB.prepare('UPDATE orders SET rider_paid = 1 WHERE id = ?').bind(o.id).run();
    return getOrder(env, o.id);
  }
  const fiber = fiberFor(env);
  try {
    const inv = await fiber.newInvoice('rider', fee, `Delivery fee ${o.code}`);
    await env.DB.prepare('UPDATE orders SET rider_invoice = ? WHERE id = ?').bind(inv.invoiceAddress, o.id).run();
    await fiber.sendPayment('vendor', inv.invoiceAddress);
    let paid = false;
    for (let i = 0; i < 20 && !paid; i++) {
      paid = (await fiber.getInvoiceStatus('rider', inv.paymentHash).catch(() => 'Open')) === 'Paid';
      if (!paid) await sleep(500);
    }
    if (!paid) throw new FiberError('Rider payment did not confirm in time');
    await env.DB.prepare('UPDATE orders SET rider_paid = 1, last_error = NULL, updated_at = ? WHERE id = ?').bind(now(), o.id).run();
    await logEvent(env, o.id, 'rider_paid');
  } catch (e) {
    await env.DB.prepare('UPDATE orders SET last_error = ?, updated_at = ? WHERE id = ?').bind(`Rider payout: ${(e as Error).message}`, now(), o.id).run();
  }
  await notify(env, o.id);
  return getOrder(env, o.id);
}

/** Buyer refuses at the door, or vendor cancels: the locked payment goes back to the buyer. */
export async function refund(env: Env, user: User, orderId: string) {
  const o = await getOrder(env, orderId);
  const isBuyer = user.role === 'buyer' && o.buyer_id === user.id;
  const isVendor = user.role === 'vendor' && o.vendor_id === user.id;
  if (!isBuyer && !isVendor) throw new HttpError(403, 'Only the buyer or the vendor can cancel this order');
  if (o.status === 'draft') {
    if (!isVendor) throw new HttpError(409, 'Nothing has been paid yet');
    await setStatus(env, o, 'expired', { last_error: 'Cancelled by vendor' });
    await notify(env, o.id);
    return getOrder(env, o.id);
  }
  if (!['awaiting_payment', 'locked'].includes(o.status)) throw new HttpError(409, `This order is already ${o.status.replace('_', ' ')}`);
  try {
    await fiberFor(env).cancelInvoice('vendor', o.payment_hash);
  } catch (e) {
    throw new HttpError(502, `Could not return the payment: ${(e as Error).message}`);
  }
  await setStatus(env, o, 'refunded', { refunded_at: now(), last_error: isBuyer ? 'Refused by buyer' : 'Cancelled by vendor' });
  await notify(env, o.id);
  return getOrder(env, o.id);
}
