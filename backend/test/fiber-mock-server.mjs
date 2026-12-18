// A stand-in for three Fiber nodes (buyer, vendor, rider) speaking JSON-RPC 2.0,
// following the documented invoice rules. Used to test FIBER_MODE=live without real nodes.
import http from 'node:http';
import crypto from 'node:crypto';

const invoices = new Map(); // payment_hash -> invoice
const byAddr = new Map();
const sha = (h) => '0x' + crypto.createHash('sha256').update(Buffer.from(h.replace(/^0x/, ''), 'hex')).digest('hex');
const calls = [];

function status(inv) {
  const now = Date.now();
  if (inv.status === 'Open' && inv.receivedAt && now >= inv.receivedAt) inv.status = 'Received';
  if (['Open', 'Received'].includes(inv.status) && now >= inv.expiresAt) inv.status = 'Expired';
  return inv.status;
}

function handle(node, method, p) {
  calls.push({ node, method, p });
  switch (method) {
    case 'new_invoice': {
      if (p.payment_hash && p.payment_preimage) throw new Error('payment_hash and payment_preimage are mutually exclusive');
      if (!/^0x[0-9a-f]+$/.test(p.amount)) throw new Error('amount must be hex');
      if (p.expiry && !/^0x[0-9a-f]+$/.test(p.expiry)) throw new Error('expiry must be hex');
      if (p.final_expiry_delta && BigInt(p.final_expiry_delta) > 14n * 86400000n) throw new Error('final_expiry_delta too large');
      const preimage = p.payment_hash ? null : (p.payment_preimage ?? '0x' + crypto.randomBytes(32).toString('hex'));
      const hash = p.payment_hash ?? sha(preimage);
      const addr = `fibt${BigInt(p.amount).toString()}1mock${hash.slice(2, 22)}`;
      const inv = { node, hash, addr, preimage, hold: !!p.payment_hash, status: 'Open', amount: p.amount,
        expiresAt: Date.now() + Number(BigInt(p.expiry ?? '0xe10')) * 1000 };
      invoices.set(hash, inv); byAddr.set(addr, inv);
      return { invoice_address: addr, invoice: { currency: p.currency, amount: p.amount, data: { payment_hash: hash, timestamp: '0x0', attrs: [] } } };
    }
    case 'parse_invoice': {
      const inv = byAddr.get(p.invoice); if (!inv) throw new Error('invalid invoice');
      return { invoice: { amount: inv.amount, data: { payment_hash: inv.hash } } };
    }
    case 'send_payment': {
      const inv = byAddr.get(p.invoice); if (!inv) throw new Error('invoice not found');
      if (status(inv) !== 'Open') throw new Error('invoice not payable: ' + inv.status);
      if (inv.hold) { inv.receivedAt = Date.now() + 700; return { payment_hash: inv.hash, status: 'Inflight' }; }
      inv.status = 'Paid'; return { payment_hash: inv.hash, status: 'Success' };
    }
    case 'get_invoice': {
      const inv = invoices.get(p.payment_hash); if (!inv) throw new Error('invoice not found');
      return { invoice_address: inv.addr, status: status(inv) };
    }
    case 'settle_invoice': {
      const inv = invoices.get(p.payment_hash); if (!inv) throw new Error('invoice not found');
      const s = status(inv);
      if (s === 'Open') throw new Error('InvoiceStillOpen');
      if (s === 'Expired') throw new Error('InvoiceAlreadyExpired');
      if (sha(p.payment_preimage) !== inv.hash) throw new Error('HashMismatch');
      inv.status = 'Paid'; return {};
    }
    case 'cancel_invoice': {
      const inv = invoices.get(p.payment_hash); if (!inv) throw new Error('invoice not found');
      const s = status(inv); if (s === 'Paid' || s === 'Cancelled') throw new Error('cannot cancel ' + s);
      inv.status = 'Cancelled'; return { invoice_address: inv.addr, status: 'Cancelled' };
    }
    case '__calls': return calls;
    default: throw new Error('unknown method ' + method);
  }
}

for (const [node, port] of [['buyer', 8231], ['vendor', 8232], ['rider', 8233]]) {
  http.createServer((req, res) => {
    let body = '';
    req.on('data', (d) => (body += d));
    req.on('end', () => {
      let out;
      try {
        const j = JSON.parse(body);
        if (j.jsonrpc !== '2.0' || !Array.isArray(j.params)) throw new Error('bad envelope');
        out = { jsonrpc: '2.0', id: j.id, result: handle(node, j.method, j.params[0] ?? {}) };
      } catch (e) {
        out = { jsonrpc: '2.0', id: null, error: { code: -32000, message: e.message } };
      }
      res.setHeader('content-type', 'application/json');
      res.end(JSON.stringify(out));
    });
  }).listen(port, () => console.log(`mock ${node} node on :${port}`));
}
