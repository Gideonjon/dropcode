import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

String naira(int v) {
  final s = v.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}₦$b';
}

String timeAgo(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// The pin-and-keyhole mark.
class DropMark extends StatelessWidget {
  const DropMark({super.key, this.size = 36, this.reversed = false});
  final double size;
  final bool reversed;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarkPainter(reversed));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.reversed);
  final bool reversed;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    canvas.scale(s);
    final tile = Paint()..color = reversed ? DC.lime : DC.vault;
    final fg = Paint()..color = reversed ? DC.vault : DC.lime;
    canvas.drawRRect(RRect.fromLTRBR(0, 0, 64, 64, const Radius.circular(18)), tile);
    final pin = Path()
      ..moveTo(32, 54)
      ..cubicTo(25.5, 45.5, 17, 38, 17, 26.5)
      ..arcToPoint(const Offset(47, 26.5), radius: const Radius.circular(15))
      ..cubicTo(47, 38, 38.5, 45.5, 32, 54)
      ..close();
    canvas.drawPath(pin, fg);
    canvas.drawCircle(const Offset(32, 25), 5, tile);
    final stem = Path()
      ..moveTo(30, 28)
      ..lineTo(28.8, 36.5)
      ..lineTo(35.2, 36.5)
      ..lineTo(34, 28)
      ..close();
    canvas.drawPath(stem, tile);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.reversed != reversed;
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 22, this.color = DC.ink, this.reversed = false});
  final double size;
  final Color color;
  final bool reversed;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        DropMark(size: size * 1.35, reversed: reversed),
        const SizedBox(width: 8),
        Text('dropcode', style: display(size, color: color, weight: FontWeight.w800)),
      ]);
}

class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.label, this.onPressed, this.icon, this.busy = false, this.lime = false, this.outlined = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final bool lime;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final bg = outlined ? Colors.transparent : (lime ? DC.lime : DC.vault);
    final fg = outlined ? DC.ink : (lime ? DC.vaultDeep : Colors.white);
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: outlined ? Colors.transparent : bg.withOpacity(0.55),
          disabledForegroundColor: fg.withOpacity(0.8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: outlined ? const BorderSide(color: DC.line, width: 1.5) : BorderSide.none),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        child: busy
            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ]),
      ),
    );
  }
}

class StatusInfo {
  final String word;
  final Color fg, bg;
  final IconData icon;
  const StatusInfo(this.word, this.fg, this.bg, this.icon);
}

StatusInfo statusInfo(String s) {
  switch (s) {
    case 'awaiting_payment':
      return const StatusInfo('Paying…', DC.locked, DC.lockedSoft, Icons.hourglass_top_rounded);
    case 'locked':
      return const StatusInfo('Paid, locked', DC.locked, DC.lockedSoft, Icons.lock_rounded);
    case 'paid':
      return const StatusInfo('Paid', DC.paid, DC.paidSoft, Icons.check_circle_rounded);
    case 'refunded':
      return const StatusInfo('Refunded', DC.refunded, DC.refundedSoft, Icons.undo_rounded);
    case 'expired':
      return const StatusInfo('Cancelled', DC.inkMuted, DC.sunken, Icons.block_rounded);
    case 'failed':
      return const StatusInfo('Failed', DC.danger, DC.dangerSoft, Icons.error_rounded);
    default:
      return const StatusInfo('Not paid', DC.inkMuted, DC.sunken, Icons.schedule_rounded);
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final s = statusInfo(status);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(s.icon, size: 14, color: s.fg),
        const SizedBox(width: 5),
        Text(s.word, style: TextStyle(color: s.fg, fontWeight: FontWeight.w800, fontSize: 12.5)),
      ]),
    );
  }
}

class Card2 extends StatelessWidget {
  const Card2({super.key, required this.child, this.color = DC.raised, this.padding = const EdgeInsets.all(18), this.onTap, this.border = true});
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final bool border;
  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: border ? Border.all(color: DC.line) : null),
            child: child,
          ),
        ),
      );
}

class OrderTile extends StatelessWidget {
  const OrderTile({super.key, required this.order, this.onTap, this.subtitle});
  final Order order;
  final VoidCallback? onTap;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card2(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: DC.vaultSoft, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.inventory_2_rounded, color: DC.vaultMid),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(order.item, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 2),
                Text(subtitle ?? '${order.code} · ${timeAgo(order.createdAt)}', style: const TextStyle(color: DC.inkMuted, fontSize: 13)),
                const SizedBox(height: 8),
                StatusBadge(order.status),
              ]),
            ),
            const SizedBox(width: 8),
            Text(naira(order.totalNgn), style: display(17, weight: FontWeight.w700)),
          ]),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.body, this.icon = Icons.inbox_rounded});
  final String title, body;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
        child: Column(children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: DC.vaultSoft, shape: BoxShape.circle),
            child: Icon(icon, color: DC.vaultMid, size: 34),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: display(22)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: const TextStyle(color: DC.inkMuted, height: 1.45)),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 12),
        child: Row(children: [Expanded(child: Text(text, style: display(20))), if (trailing != null) trailing!]),
      );
}

/// Steps along the top of a tracking screen.
class Steps extends StatelessWidget {
  const Steps({super.key, required this.labels, required this.current});
  final List<String> labels;
  final int current; // index of active step; labels.length = all done
  @override
  Widget build(BuildContext context) => Row(
        children: List.generate(labels.length, (i) {
          final done = i < current;
          final active = i == current;
          return Expanded(
            child: Column(children: [
              Row(children: [
                Expanded(child: Container(height: 3, color: i == 0 ? Colors.transparent : (done || active ? DC.vaultMid : DC.line))),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? DC.vaultMid : (active ? DC.lime : DC.raised),
                    border: Border.all(color: done || active ? DC.vaultMid : DC.line, width: 2),
                  ),
                  child: done ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
                ),
                Expanded(child: Container(height: 3, color: i == labels.length - 1 ? Colors.transparent : (done ? DC.vaultMid : DC.line))),
              ]),
              const SizedBox(height: 6),
              Text(labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: done || active ? DC.ink : DC.inkMuted)),
            ]),
          );
        }),
      );
}

/// Keeps content a comfortable phone width on large web screens.
class PhoneWidth extends StatelessWidget {
  const PhoneWidth({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child));
}
