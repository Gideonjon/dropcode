import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api.dart';
import '../live.dart';
import '../main.dart' show showAccountSheet;
import '../secret.dart';
import '../theme.dart';
import '../widgets.dart';

/* ================================================================ home */

class RiderHome extends StatefulWidget {
  const RiderHome({super.key});
  @override
  State<RiderHome> createState() => _RiderHomeState();
}

class _RiderHomeState extends State<RiderHome> {
  int tab = 0;
  List<Order>? available;
  List<Order>? mine;
  late final Live jobsLive;
  late final Live meLive;
  final subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    load();
    jobsLive = Live('riders')..connect();
    meLive = Live('me')..connect();
    subs.add(jobsLive.stream.listen((_) => load()));
    subs.add(meLive.stream.listen((_) => load()));
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    jobsLive.close();
    meLive.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([Api.i.orders(scope: 'available'), Api.i.orders()]);
      if (!mounted) return;
      setState(() {
        available = r[0];
        mine = r[1];
      });
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  void open(Order o) => Navigator.push(context, MaterialPageRoute(builder: (_) => RiderJobScreen(orderId: o.id))).then((_) => load());

  @override
  Widget build(BuildContext context) {
    final u = Api.i.user!;
    final activeMine = (mine ?? []).where((o) => o.status == 'locked').toList();
    final done = (mine ?? []).where((o) => o.status == 'paid').toList();
    final earned = done.where((o) => o.riderPaid).fold<int>(0, (s, o) => s + o.deliveryFeeNgn);
    return Scaffold(
      backgroundColor: DC.surface,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: Badge(isLabelVisible: (available?.length ?? 0) > 0, label: Text('${available?.length ?? 0}'), child: const Icon(Icons.work_outline_rounded)), label: 'Jobs'),
          const NavigationDestination(icon: Icon(Icons.two_wheeler_rounded), label: 'My drops'),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: PhoneWidth(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 32), children: [
              Row(children: [
                const DropMark(size: 34),
                const SizedBox(width: 10),
                Text('rider', style: display(22)),
                const Spacer(),
                IconButton.filledTonal(onPressed: () => showAccountSheet(context), icon: const Icon(Icons.person_rounded), tooltip: 'Account'),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: DC.lime, borderRadius: BorderRadius.circular(26)),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Hi ${u.firstName}', style: const TextStyle(fontWeight: FontWeight.w800, color: DC.vaultDeep)),
                      const SizedBox(height: 4),
                      Text(naira(earned), style: display(36, color: DC.vaultDeep, weight: FontWeight.w700)),
                      const Text('earned from drops. Paid per scan.', style: TextStyle(color: DC.vaultDeep, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  Column(children: [
                    Text('${done.length}', style: display(30, color: DC.vaultDeep)),
                    const Text('done', style: TextStyle(color: DC.vaultDeep, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
              if (tab == 0) ...[
                const SectionTitle('Ready for pickup'),
                if (available == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
                if (available != null && available!.isEmpty)
                  const EmptyState(title: 'No jobs right now', body: 'Paid orders waiting for a rider show up here instantly.', icon: Icons.work_outline_rounded),
                ...(available ?? []).map((o) => _JobTile(order: o, onTap: () => open(o))),
              ] else ...[
                const SectionTitle('Delivering now'),
                if (activeMine.isEmpty) const EmptyState(title: 'Nothing on the road', body: 'Take a job from the Jobs tab.', icon: Icons.two_wheeler_rounded),
                ...activeMine.map((o) => _JobTile(order: o, onTap: () => open(o))),
                if (done.isNotEmpty) ...[
                  const SectionTitle('Completed'),
                  ...done.map((o) => OrderTile(order: o, subtitle: '+${naira(o.deliveryFeeNgn)} · ${timeAgo(o.createdAt)}', onTap: () => open(o))),
                ],
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile({required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card2(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const StatusBadge('locked'),
              const Spacer(),
              Text('+${naira(order.deliveryFeeNgn)}', style: display(20, color: DC.vaultMid, weight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            Text(order.item, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text('From ${order.vendor?.name ?? ''} to ${order.buyer?.name ?? ''}', style: const TextStyle(color: DC.inkMuted)),
            if (order.address != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.place_rounded, size: 16, color: DC.inkMuted),
                const SizedBox(width: 4),
                Expanded(child: Text(order.address!, style: const TextStyle(color: DC.inkMuted, fontSize: 13))),
              ]),
            ],
          ]),
        ),
      );
}

/* ================================================================= job */

class RiderJobScreen extends StatefulWidget {
  const RiderJobScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<RiderJobScreen> createState() => _RiderJobScreenState();
}

class _RiderJobScreenState extends State<RiderJobScreen> {
  Order? order;
  bool busy = false;
  Live? live;
  StreamSubscription? sub;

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

  Future<void> _accept() async {
    setState(() => busy = true);
    try {
      final o = await Api.i.accept(widget.orderId);
      if (mounted) setState(() => order = o);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit(String raw) async {
    final parsed = parseScanned(raw);
    if (parsed == null) {
      toast(context, 'That isn’t a DropCode');
      return;
    }
    final scannedOrder = parsed.orderId;
    final preimage = parsed.preimage;
    final o = order!;
    if (scannedOrder != null && scannedOrder != o.id) {
      toast(context, 'That code is for a different order');
      return;
    }
    setState(() => busy = true);
    try {
      final paid = await Api.i.deliver(o.id, preimage);
      if (!mounted) return;
      setState(() => order = paid);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _scan() async {
    final v = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanScreen()));
    if (v != null) await _submit(v);
  }

  Future<void> _type() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Type the code'),
        content: TextField(
          controller: c,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'The 64 letters and numbers under the buyer’s QR code'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Confirm delivery')),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty) await _submit(v);
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (o == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final me = Api.i.user!;
    final mine = o.rider?.id == me.id;

    if (o.status == 'paid') return _done(o);

    return Scaffold(
      appBar: AppBar(title: Text(o.code, style: display(20)), actions: [Padding(padding: const EdgeInsets.only(right: 14), child: StatusBadge(o.status))]),
      body: PhoneWidth(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          Text(o.item, style: display(28)),
          const SizedBox(height: 6),
          Text('Fee for this drop: ${naira(o.deliveryFeeNgn)}', style: const TextStyle(color: DC.vaultMid, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Card2(
            child: Column(children: [
              _Row(icon: Icons.storefront_rounded, label: 'Pick up from', value: '${o.vendor?.name ?? ''}\n${o.vendor?.phone ?? ''}'),
              const Divider(height: 22, color: DC.line),
              _Row(icon: Icons.person_rounded, label: 'Deliver to', value: '${o.buyer?.name ?? ''}\n${o.buyer?.phone ?? ''}'),
              if (o.address != null) ...[
                const Divider(height: 22, color: DC.line),
                _Row(icon: Icons.place_rounded, label: 'Address', value: o.address!),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          if (o.status == 'locked')
            Card2(
              color: DC.lockedSoft,
              border: false,
              child: Row(children: [
                const Icon(Icons.lock_rounded, color: DC.locked),
                const SizedBox(width: 10),
                Expanded(child: Text('${naira(o.totalNgn)} is locked. No code, no handover: let the buyer check the item, then scan.', style: const TextStyle(height: 1.4))),
              ]),
            ),
          if (o.status != 'locked')
            Card2(color: DC.sunken, border: false, child: Text('This order is ${statusInfo(o.status).word.toLowerCase()}. Nothing to deliver.')),
          const SizedBox(height: 18),
          if (o.status == 'locked' && o.rider == null) BigButton(label: 'Take this delivery', icon: Icons.check_rounded, busy: busy, onPressed: _accept),
          if (o.status == 'locked' && mine) ...[
            BigButton(label: 'Scan buyer’s code', lime: true, icon: Icons.qr_code_scanner_rounded, busy: busy, onPressed: _scan),
            const SizedBox(height: 10),
            BigButton(label: 'Camera not working? Type the code', outlined: true, onPressed: busy ? null : _type),
          ],
          if (o.status == 'locked' && o.rider != null && !mine) const Text('Another rider is delivering this order.', style: TextStyle(color: DC.inkMuted)),
        ]),
      ),
    );
  }

  Widget _done(Order o) => Scaffold(
        backgroundColor: DC.vault,
        appBar: AppBar(backgroundColor: DC.vault, foregroundColor: Colors.white),
        body: PhoneWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
            child: Column(children: [
              const Spacer(),
              Container(
                width: 110,
                height: 110,
                decoration: const BoxDecoration(color: DC.lime, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 62, color: DC.vaultDeep),
              ),
              const SizedBox(height: 22),
              Text('Delivered.\nPaid. Done.', textAlign: TextAlign.center, style: display(40, color: Colors.white, height: 1.0)),
              const SizedBox(height: 14),
              Text('${o.vendor?.name ?? 'The vendor'} received ${naira(o.amountNgn)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                child: Text(o.riderPaid ? '+${naira(o.deliveryFeeNgn)} paid to you' : 'Your ${naira(o.deliveryFeeNgn)} fee is on its way…',
                    style: display(22, color: DC.lime, weight: FontWeight.w700)),
              ),
              const Spacer(),
              BigButton(label: 'Next drop', lime: true, icon: Icons.arrow_forward_rounded, onPressed: () => Navigator.pop(context)),
            ]),
          ),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: DC.vaultMid, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: DC.inkMuted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35)),
          ]),
        ),
      ]);
}

/* ================================================================ scan */

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool handled = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Scan the buyer’s code')),
      body: Stack(children: [
        MobileScanner(
          controller: controller,
          onDetect: (capture) {
            if (handled || capture.barcodes.isEmpty) return;
            final v = capture.barcodes.first.rawValue;
            if (v == null || parseScanned(v) == null) return;
            handled = true;
            Navigator.pop(context, v);
          },
        ),
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(border: Border.all(color: DC.lime, width: 4), borderRadius: BorderRadius.circular(30)),
          ),
        ),
        const Positioned(
          left: 24,
          right: 24,
          bottom: 40,
          child: Text('Hand over the item first. Payment confirms in a second.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
        ),
      ]),
    );
  }
}
