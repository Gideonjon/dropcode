import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api.dart';
import '../live.dart';
import '../main.dart' show showAccountSheet;
import '../secret.dart';
import '../theme.dart';
import '../widgets.dart';

/* ================================================================ home */

class BuyerHome extends StatefulWidget {
  const BuyerHome({super.key});
  @override
  State<BuyerHome> createState() => _BuyerHomeState();
}

class _BuyerHomeState extends State<BuyerHome> {
  List<Order>? orders;
  String? error;
  final link = TextEditingController();
  late final Live live;
  StreamSubscription? sub;

  @override
  void initState() {
    super.initState();
    load();
    live = Live('me')..connect();
    sub = live.stream.listen((o) {
      if (!mounted) return;
      setState(() {
        final list = [...?orders];
        final i = list.indexWhere((x) => x.id == o.id);
        if (i >= 0) {
          list[i] = o;
        } else {
          list.insert(0, o);
        }
        orders = list;
      });
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    live.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final o = await Api.i.orders();
      if (mounted) {
        setState(() {
          orders = o;
          error = null;
        });
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void openLink() {
    final v = link.text.trim();
    if (v.isEmpty) return;
    final m = RegExp(r'/o/([A-Za-z0-9\-]+)').firstMatch(v);
    final id = m != null ? m.group(1)! : v.toUpperCase().replaceAll(' ', '');
    link.clear();
    Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(orderId: id))).then((_) => load());
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.i.user!;
    final active = (orders ?? []).where((o) => o.isActive).toList();
    final past = (orders ?? []).where((o) => !o.isActive && o.status != 'draft').toList();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: PhoneWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              children: [
                Row(children: [
                  const DropMark(size: 34),
                  const Spacer(),
                  IconButton.filledTonal(onPressed: () => showAccountSheet(context), icon: const Icon(Icons.person_rounded), tooltip: 'Account'),
                ]),
                const SizedBox(height: 18),
                Text('Hi ${u.firstName},', style: display(34)),
                Text('what’s on its way?', style: display(34, color: DC.vaultMid)),
                const SizedBox(height: 18),
                // Glovo-style search bar: paste a vendor's link or type the order code.
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  decoration: BoxDecoration(color: DC.raised, borderRadius: BorderRadius.circular(22), border: Border.all(color: DC.line)),
                  child: Row(children: [
                    const Icon(Icons.link_rounded, color: DC.inkMuted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: link,
                        onSubmitted: (_) => openLink(),
                        decoration: const InputDecoration(
                          hintText: 'Paste order link or code (DC-12345)',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: openLink,
                      style: FilledButton.styleFrom(backgroundColor: DC.vault, minimumSize: const Size(64, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      child: const Text('Open', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: DC.danger))),
                if (orders == null && error == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
                if (active.isNotEmpty) ...[
                  const SectionTitle('On the way'),
                  ...active.map((o) => _ActiveCard(order: o, onTap: () => _track(o))),
                ],
                if (orders != null && active.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: Card2(
                      color: DC.vault,
                      border: false,
                      padding: const EdgeInsets.all(22),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Shop without fear.', style: display(26, color: Colors.white)),
                        const SizedBox(height: 8),
                        const Text('Ask your vendor for their DropCode link. You pay now, your money stays locked, and it only moves when you show your code at the door.',
                            style: TextStyle(color: Colors.white70, height: 1.45)),
                        const SizedBox(height: 14),
                        Wrap(spacing: 8, runSpacing: 8, children: const [
                          _Chip('1 · Pay and lock'),
                          _Chip('2 · Check your item'),
                          _Chip('3 · Show your code'),
                        ]),
                      ]),
                    ),
                  ),
                if (past.isNotEmpty) ...[
                  const SectionTitle('History'),
                  ...past.map((o) => OrderTile(order: o, subtitle: '${o.vendor?.name ?? ''} · ${timeAgo(o.createdAt)}', onTap: () => _track(o))),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _track(Order o) => Navigator.push(context, MaterialPageRoute(builder: (_) => TrackScreen(orderId: o.id))).then((_) => load());
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: const TextStyle(color: DC.lime, fontWeight: FontWeight.w700, fontSize: 12.5)),
      );
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card2(
          color: DC.lime,
          border: false,
          onTap: onTap,
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [StatusBadge(order.status), const Spacer(), Text(order.code, style: const TextStyle(fontWeight: FontWeight.w700, color: DC.vaultDeep))]),
            const SizedBox(height: 14),
            Text(order.item, style: display(24, color: DC.vaultDeep)),
            const SizedBox(height: 4),
            Text('${order.vendor?.name ?? ''} · ${naira(order.totalNgn)}', style: const TextStyle(color: DC.vaultDeep, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Row(children: [
              const Icon(Icons.qr_code_2_rounded, color: DC.vaultDeep),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(order.rider != null ? '${order.rider!.name} is bringing it. Tap for your code.' : 'Tap to see your delivery code',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: DC.vaultDeep))),
              const Icon(Icons.arrow_forward_rounded, color: DC.vaultDeep),
            ]),
          ]),
        ),
      );
}

/* ============================================================ checkout */

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Order? order;
  String? error;
  bool paying = false;
  final address = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final o = await Api.i.order(widget.orderId);
      if (!mounted) return;
      if (o.status != 'draft' && o.buyer?.id == Api.i.user?.id) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TrackScreen(orderId: o.id)));
        return;
      }
      setState(() {
        order = o;
        address.text = o.address ?? '';
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _pay() async {
    final o = order!;
    setState(() => paying = true);
    final secret = DeliverySecret.generate();
    // Save the code on this phone before paying, so it's never lost.
    await DeliverySecret.save(o.id, secret);
    try {
      final paid = await Api.i.checkout(o.id, secret.hash, address: address.text.trim());
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TrackScreen(orderId: paid.id)));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Scaffold(
      appBar: AppBar(title: Text('Checkout', style: display(22))),
      body: error != null
          ? PhoneWidth(child: EmptyState(title: 'Order not found', body: error!, icon: Icons.search_off_rounded))
          : o == null
              ? const Center(child: CircularProgressIndicator())
              : o.status != 'draft'
                  ? PhoneWidth(child: EmptyState(title: 'Already paid', body: 'Someone has already paid for ${o.code}.', icon: Icons.lock_rounded))
                  : PhoneWidth(
                      child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 140), children: [
                        Text('From ${o.vendor?.name ?? 'your vendor'}', style: const TextStyle(color: DC.inkMuted, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        OrderTile(order: o),
                        Card2(
                          child: Column(children: [
                            _Line('Item', naira(o.amountNgn)),
                            _Line('Delivery', naira(o.deliveryFeeNgn)),
                            const _Line('DropCode protection', 'Free', accent: true),
                            const Divider(height: 26, color: DC.line),
                            Row(children: [
                              const Text('Total', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                              const Spacer(),
                              Text(naira(o.totalNgn), style: display(28, weight: FontWeight.w700)),
                            ]),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        const Text('Deliver to', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        TextField(controller: address, decoration: const InputDecoration(hintText: 'House number, street, area')),
                        const SizedBox(height: 16),
                        Card2(
                          color: DC.vaultSoft,
                          border: false,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Row(children: [
                              Icon(Icons.lock_rounded, color: DC.vaultMid, size: 20),
                              SizedBox(width: 8),
                              Expanded(child: Text('Money locked. Not lost.', style: TextStyle(fontWeight: FontWeight.w800))),
                            ]),
                            const SizedBox(height: 8),
                            Text(
                              '${o.vendor?.name ?? 'The vendor'} can see your payment is real, but can’t touch it until you show your code at the door. Wrong item? Refuse it and the money comes straight back.',
                              style: const TextStyle(color: DC.inkMuted, height: 1.45),
                            ),
                          ]),
                        ),
                      ]),
                    ),
      bottomNavigationBar: o != null && o.status == 'draft'
          ? SafeArea(
              child: PhoneWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    BigButton(label: 'Pay ${naira(o.totalNgn)}', icon: Icons.lock_rounded, busy: paying, onPressed: _pay),
                    const SizedBox(height: 6),
                    const Text('Paid instantly over Fiber Network', style: TextStyle(color: DC.inkMuted, fontSize: 12)),
                  ]),
                ),
              ),
            )
          : null,
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.accent = false});
  final String label, value;
  final bool accent;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(label, style: const TextStyle(color: DC.inkMuted)),
          const Spacer(),
          Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: accent ? DC.vaultMid : DC.ink)),
        ]),
      );
}

/* ============================================================ tracking */

class TrackScreen extends StatefulWidget {
  const TrackScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends State<TrackScreen> {
  Order? order;
  DeliverySecret? secret;
  bool reveal = false;
  bool refusing = false;
  Live? live;
  StreamSubscription? sub;
  Timer? poll;

  @override
  void initState() {
    super.initState();
    _load(sync: true);
    DeliverySecret.load(widget.orderId).then((s) {
      if (mounted) setState(() => secret = s);
    });
  }

  void _listen(String id) {
    if (live != null) return;
    live = Live('order:$id')..connect();
    sub = live!.stream.listen((o) {
      if (mounted) setState(() => order = o);
    });
    // Safety net if the socket drops: refresh every few seconds while the payment is in flight.
    poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (order?.isActive == true) _load(sync: order?.status == 'awaiting_payment');
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    live?.close();
    poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool sync = false}) async {
    try {
      final o = await Api.i.order(widget.orderId, sync: sync);
      if (!mounted) return;
      setState(() => order = o);
      _listen(o.id);
      if (secret == null) {
        final s = await DeliverySecret.load(o.id);
        if (mounted && s != null) setState(() => secret = s);
      }
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _refuse() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Refuse this delivery?'),
        content: const Text('The payment is cancelled and your money comes straight back to you. Hand the item back to the rider.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep order')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: DC.danger), onPressed: () => Navigator.pop(ctx, true), child: const Text('Refuse and refund')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => refusing = true);
    try {
      final o = await Api.i.refuse(widget.orderId);
      if (mounted) setState(() => order = o);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => refusing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (o == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    int step = 0;
    if (o.status == 'locked') step = o.rider == null ? 1 : 2;
    if (o.status == 'paid') step = 4;
    return Scaffold(
      appBar: AppBar(title: Text(o.code, style: display(20)), actions: [Padding(padding: const EdgeInsets.only(right: 14), child: StatusBadge(o.status))]),
      body: PhoneWidth(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          if (o.status != 'refunded' && o.status != 'expired') ...[
            Steps(labels: const ['Paying', 'Locked', 'On the way', 'At your door'], current: step),
            const SizedBox(height: 22),
          ],
          ..._body(o),
        ]),
      ),
    );
  }

  List<Widget> _body(Order o) {
    switch (o.status) {
      case 'awaiting_payment':
        return [
          Text('Locking your payment…', style: display(30)),
          const SizedBox(height: 8),
          const Text('Sending over Fiber Network. This takes a second or two.', style: TextStyle(color: DC.inkMuted)),
          const SizedBox(height: 30),
          const Center(child: CircularProgressIndicator()),
        ];
      case 'locked':
        return [
          Text(o.rider != null ? '${o.rider!.name} is bringing it' : 'Money locked. Not lost.', style: display(30)),
          const SizedBox(height: 6),
          Text(o.rider != null ? 'Check it. Then show your code.' : '${naira(o.totalNgn)} is held safely until you show your code.',
              style: const TextStyle(color: DC.inkMuted, fontSize: 15)),
          const SizedBox(height: 18),
          _codeCard(o),
          const SizedBox(height: 14),
          OrderTile(order: o, subtitle: o.vendor?.name),
          const SizedBox(height: 6),
          BigButton(label: 'Item not right? Refuse delivery', outlined: true, busy: refusing, onPressed: _refuse),
        ];
      case 'paid':
        return [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(color: DC.lime, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 54, color: DC.vaultDeep),
            ),
          ),
          const SizedBox(height: 18),
          Text('Delivered. Paid. Done.', textAlign: TextAlign.center, style: display(32)),
          const SizedBox(height: 8),
          Text('${o.vendor?.name ?? 'The vendor'} has been paid ${naira(o.amountNgn)}.', textAlign: TextAlign.center, style: const TextStyle(color: DC.inkMuted)),
          const SizedBox(height: 20),
          OrderTile(order: o, subtitle: o.vendor?.name),
        ];
      case 'refunded':
      case 'expired':
        return [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(color: DC.refundedSoft, shape: BoxShape.circle),
              child: const Icon(Icons.undo_rounded, size: 48, color: DC.refunded),
            ),
          ),
          const SizedBox(height: 18),
          Text(o.status == 'refunded' ? 'Your money is back with you' : 'Order cancelled', textAlign: TextAlign.center, style: display(30)),
          const SizedBox(height: 8),
          Text(o.status == 'refunded' ? '${naira(o.totalNgn)} was released back to your wallet. No fees taken.' : 'Nothing was charged.',
              textAlign: TextAlign.center, style: const TextStyle(color: DC.inkMuted)),
          const SizedBox(height: 20),
          OrderTile(order: o, subtitle: o.vendor?.name),
        ];
      default:
        return [OrderTile(order: o)];
    }
  }

  Widget _codeCard(Order o) {
    final s = secret;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: DC.vault, borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        Row(children: [
          const Icon(Icons.lock_rounded, color: DC.lime, size: 18),
          const SizedBox(width: 8),
          const Expanded(child: Text('Your delivery code', style: TextStyle(color: DC.lime, fontWeight: FontWeight.w800))),
          if (o.expiresAt != null)
            Text('Expires ${_expires(o.expiresAt!)}', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 18),
        if (s == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('This code was created on another device. Open DropCode on the phone you paid with.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white, height: 1.4)),
          )
        else if (!reveal)
          GestureDetector(
            onTap: () => setState(() => reveal = true),
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(color: DC.vaultDeep, borderRadius: BorderRadius.circular(22), border: Border.all(color: DC.lime.withOpacity(0.45), width: 1.5)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const DropMark(size: 64, reversed: true),
                const SizedBox(height: 14),
                const Text('Tap to show code', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Check your item first', style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 13)),
              ]),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
            child: QrImageView(data: s.qrPayload(o.id), version: QrVersions.auto, size: 210, backgroundColor: Colors.white),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onLongPress: () {
              Clipboard.setData(ClipboardData(text: s.preimage));
              toast(context, 'Code copied');
            },
            child: Text(s.grouped,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'monospace', color: DC.lime, fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.5, letterSpacing: 0.5)),
          ),
          const SizedBox(height: 10),
          TextButton(onPressed: () => setState(() => reveal = false), child: const Text('Hide code', style: TextStyle(color: Colors.white70))),
        ],
        const SizedBox(height: 8),
        const Text('Show this only after you check your item. Anyone with this code can release the payment.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4)),
      ]),
    );
  }

  String _expires(int at) {
    final d = DateTime.fromMillisecondsSinceEpoch(at).difference(DateTime.now());
    if (d.isNegative) return 'now';
    if (d.inHours >= 1) return 'in ${d.inHours}h';
    return 'in ${d.inMinutes}m';
  }
}
