import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api.dart';
import '../live.dart';
import '../main.dart' show showAccountSheet;
import '../theme.dart';
import '../widgets.dart';

/* ================================================================ home */

class VendorHome extends StatefulWidget {
  const VendorHome({super.key});
  @override
  State<VendorHome> createState() => _VendorHomeState();
}

class _VendorHomeState extends State<VendorHome> {
  List<Order>? orders;
  VendorSummary? summary;
  String filter = 'all';
  late final Live live;
  StreamSubscription? sub;

  @override
  void initState() {
    super.initState();
    load();
    live = Live('me')..connect();
    sub = live.stream.listen((_) => load());
  }

  @override
  void dispose() {
    sub?.cancel();
    live.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([Api.i.orders(), Api.i.vendorSummary()]);
      if (!mounted) return;
      setState(() {
        orders = r[0] as List<Order>;
        summary = r[1] as VendorSummary;
      });
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> newOrder() async {
    final o = await showModalBottomSheet<Order>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: DC.raised,
      builder: (_) => const NewOrderSheet(),
    );
    if (o != null && mounted) {
      await load();
      if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => VendorOrderScreen(orderId: o.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.i.user!;
    final s = summary;
    final list = (orders ?? []).where((o) {
      if (filter == 'active') return o.status == 'draft' || o.isActive;
      if (filter == 'done') return !o.isActive && o.status != 'draft';
      return true;
    }).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: newOrder,
        backgroundColor: DC.vault,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New order', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: PhoneWidth(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 100), children: [
              Row(children: [
                CircleAvatar(backgroundColor: DC.vault, child: Text(u.name.substring(0, 1).toUpperCase(), style: display(18, color: DC.lime))),
                const SizedBox(width: 10),
                Expanded(child: Text(u.name, style: display(20), overflow: TextOverflow.ellipsis)),
                IconButton.filledTonal(onPressed: () => showAccountSheet(context), icon: const Icon(Icons.settings_rounded), tooltip: 'Account'),
              ]),
              const SizedBox(height: 16),
              // Bumpa-style balance card
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: DC.vault, borderRadius: BorderRadius.circular(28)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Paid to you', style: TextStyle(color: DC.lime, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(s == null ? '—' : naira(s.earnedNgn), style: display(40, color: Colors.white, weight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _Pill(s == null ? 'Loading…' : '${naira(s.lockedNgn)} locked in ${s.lockedCount} ${s.lockedCount == 1 ? 'delivery' : 'deliveries'}', lime: true),
                    const _Pill('0 fake alerts'),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Stat(label: 'Delivered', value: '${s?.delivered ?? 0}', icon: Icons.check_circle_rounded)),
                const SizedBox(width: 10),
                Expanded(child: _Stat(label: 'Locked', value: '${s?.lockedCount ?? 0}', icon: Icons.lock_rounded)),
                const SizedBox(width: 10),
                Expanded(child: _Stat(label: 'Refunded', value: '${s?.refunded ?? 0}', icon: Icons.undo_rounded)),
              ]),
              SectionTitle('Orders',
                  trailing: SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, selectedBackgroundColor: DC.lime),
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('All')),
                      ButtonSegment(value: 'active', label: Text('Active')),
                      ButtonSegment(value: 'done', label: Text('Done')),
                    ],
                    selected: {filter},
                    onSelectionChanged: (v) => setState(() => filter = v.first),
                  )),
              if (orders == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              if (orders != null && list.isEmpty)
                const EmptyState(
                    title: 'No orders yet', body: 'Tap “New order”, then send the link to your customer on WhatsApp or Instagram.', icon: Icons.storefront_rounded),
              ...list.map((o) => OrderTile(
                    order: o,
                    subtitle: o.buyer != null ? '${o.buyer!.name} · ${o.code}' : '${o.code} · waiting for buyer',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VendorOrderScreen(orderId: o.id))).then((_) => load()),
                  )),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.lime = false});
  final String text;
  final bool lime;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: lime ? DC.lime.withOpacity(0.16) : Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(color: lime ? DC.lime : Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card2(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: DC.vaultMid, size: 20),
          const SizedBox(height: 8),
          Text(value, style: display(24, weight: FontWeight.w700)),
          Text(label, style: const TextStyle(color: DC.inkMuted, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

/* =========================================================== new order */

class NewOrderSheet extends StatefulWidget {
  const NewOrderSheet({super.key});
  @override
  State<NewOrderSheet> createState() => _NewOrderSheetState();
}

class _NewOrderSheetState extends State<NewOrderSheet> {
  final item = TextEditingController();
  final amount = TextEditingController();
  final fee = TextEditingController(text: '1500');
  final address = TextEditingController();
  bool busy = false;

  int _num(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;

  Future<void> create() async {
    setState(() => busy = true);
    try {
      final o = await Api.i.createOrder(item: item.text.trim(), amountNgn: _num(amount), deliveryFeeNgn: _num(fee), address: address.text.trim());
      if (mounted) Navigator.pop(context, o);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New order', style: display(28)),
            const SizedBox(height: 4),
            const Text('You’ll get a link to send your customer. They pay, the money locks, and it’s yours when they show the code.',
                style: TextStyle(color: DC.inkMuted, height: 1.4)),
            const SizedBox(height: 18),
            TextField(controller: item, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'What are you selling?', hintText: 'Ankara two-piece, size M')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: amount, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Price (₦)', hintText: '24500'))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: fee, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Delivery (₦)'))),
            ]),
            const SizedBox(height: 12),
            TextField(controller: address, decoration: const InputDecoration(labelText: 'Delivery address (optional)', hintText: 'The buyer can add it at checkout')),
            const SizedBox(height: 8),
            const Text('The delivery fee goes straight to the rider when the code is scanned.', style: TextStyle(color: DC.inkMuted, fontSize: 12.5)),
            const SizedBox(height: 18),
            BigButton(label: 'Create order link', icon: Icons.link_rounded, busy: busy, onPressed: create),
          ]),
        ),
      ),
    );
  }
}

/* =========================================================== order view */

class VendorOrderScreen extends StatefulWidget {
  const VendorOrderScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<VendorOrderScreen> createState() => _VendorOrderScreenState();
}

class _VendorOrderScreenState extends State<VendorOrderScreen> {
  Order? order;
  Live? live;
  StreamSubscription? sub;
  bool cancelling = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    sub?.cancel();
    live?.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await Api.i.order(widget.orderId);
      if (!mounted) return;
      setState(() => order = o);
      if (live == null) {
        live = Live('order:${o.id}')..connect();
        sub = live!.stream.listen((x) {
      if (mounted) setState(() => order = x);
    });
      }
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _cancel() async {
    setState(() => cancelling = true);
    try {
      final o = await Api.i.refuse(widget.orderId);
      if (mounted) setState(() => order = o);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (o == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final link = o.fullShareUrl();
    final waText = 'Pay for your ${o.item} with DropCode. Your money stays locked until you check it and show your code at the door: $link';
    return Scaffold(
      appBar: AppBar(title: Text(o.code, style: display(20)), actions: [Padding(padding: const EdgeInsets.only(right: 14), child: StatusBadge(o.status))]),
      body: PhoneWidth(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          OrderTile(order: o, subtitle: o.buyer != null ? 'Buyer: ${o.buyer!.name}' : 'Waiting for the buyer to pay'),
          if (o.status == 'draft') ...[
            Card2(
              child: Column(children: [
                Text('Send this to your customer', style: display(20)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: DC.line)),
                  child: QrImageView(data: link, size: 170, backgroundColor: Colors.white),
                ),
                const SizedBox(height: 12),
                SelectableText(link, textAlign: TextAlign.center, style: const TextStyle(color: DC.inkMuted, fontSize: 12.5)),
                const SizedBox(height: 4),
                Text('Or tell them the code ${o.code}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: BigButton(
                      label: 'Copy link',
                      icon: Icons.copy_rounded,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: link));
                        toast(context, 'Link copied');
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BigButton(
                      label: 'Copy message',
                      lime: true,
                      icon: Icons.chat_rounded,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: waText));
                        toast(context, 'Message copied. Paste it in WhatsApp.');
                      },
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            BigButton(label: 'Cancel order', outlined: true, busy: cancelling, onPressed: _cancel),
          ],
          if (o.status == 'awaiting_payment') _Banner(icon: Icons.hourglass_top_rounded, title: 'Payment on its way…', body: '${o.buyer?.name ?? 'The buyer'} is paying now.'),
          if (o.status == 'locked') ...[
            _Banner(
              icon: Icons.lock_rounded,
              title: '${naira(o.amountNgn)} locked. Safe to dispatch.',
              body: 'The money is real and committed. It reaches you the second ${o.buyer?.name ?? 'the buyer'} shows their code to the rider.',
              color: DC.lockedSoft,
              fg: DC.locked,
            ),
            const SizedBox(height: 10),
            Card2(
              child: Row(children: [
                const Icon(Icons.two_wheeler_rounded, color: DC.vaultMid),
                const SizedBox(width: 10),
                Expanded(child: Text(o.rider != null ? '${o.rider!.name} is delivering' : 'Waiting for a rider to pick it up', style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
            if (o.address != null) ...[
              const SizedBox(height: 10),
              Card2(child: Row(children: [const Icon(Icons.place_rounded, color: DC.vaultMid), const SizedBox(width: 10), Expanded(child: Text(o.address!))])),
            ],
            const SizedBox(height: 12),
            BigButton(label: 'Cancel and refund buyer', outlined: true, busy: cancelling, onPressed: _cancel),
          ],
          if (o.status == 'paid') ...[
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: DC.vault, borderRadius: BorderRadius.circular(28)),
              child: Column(children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: const BoxDecoration(color: DC.lime, shape: BoxShape.circle),
                  child: const Icon(Icons.check_rounded, size: 46, color: DC.vaultDeep),
                ),
                const SizedBox(height: 14),
                Text('Delivered. Paid. Done.', textAlign: TextAlign.center, style: display(30, color: Colors.white)),
                const SizedBox(height: 6),
                Text(naira(o.amountNgn), style: display(40, color: DC.lime, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(o.riderPaid ? '${o.rider?.name ?? 'Rider'} paid ${naira(o.deliveryFeeNgn)} delivery fee' : 'Paying the rider…',
                    style: const TextStyle(color: Colors.white70)),
              ]),
            ),
            if (!o.riderPaid && o.lastError != null) ...[
              const SizedBox(height: 10),
              Text(o.lastError!, style: const TextStyle(color: DC.danger)),
              const SizedBox(height: 8),
              BigButton(
                label: 'Retry rider payment',
                outlined: true,
                onPressed: () async {
                  try {
                    final x = await Api.i.payRider(o.id);
                    if (mounted) setState(() => order = x);
                  } on ApiError catch (e) {
                    if (context.mounted) toast(context, e.message);
                  }
                },
              ),
            ],
          ],
          if (o.status == 'refunded' || o.status == 'expired')
            _Banner(
              icon: Icons.undo_rounded,
              title: o.status == 'refunded' ? 'Refunded to the buyer' : 'Order cancelled',
              body: o.lastError ?? 'No money moved.',
              color: DC.refundedSoft,
              fg: DC.refunded,
            ),
        ]),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.title, required this.body, this.color = DC.vaultSoft, this.fg = DC.vaultMid});
  final IconData icon;
  final String title, body;
  final Color color, fg;
  @override
  Widget build(BuildContext context) => Card2(
        color: color,
        border: false,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 4),
              Text(body, style: const TextStyle(color: DC.inkMuted, height: 1.4)),
            ]),
          ),
        ]),
      );
}
