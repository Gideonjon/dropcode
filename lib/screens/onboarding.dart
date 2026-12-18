import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  String? role;
  final name = TextEditingController();
  final phone = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Someone opening a vendor's order link is almost always a buyer.
    if (Api.i.pendingOrderId != null) role = 'buyer';
  }

  Future<void> go() async {
    if (role == null) return;
    setState(() => busy = true);
    try {
      await Api.i.signIn(name.text.trim(), phone.text.trim(), role!);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DC.lime,
      body: SafeArea(
        child: PhoneWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
            children: [
              const Wordmark(size: 24),
              const SizedBox(height: 40),
              Text(Api.i.pendingOrderId != null ? 'Your order is waiting.' : 'Pay on delivery,\nwithout the cash.', style: display(44, height: 0.98)),
              const SizedBox(height: 14),
              Text(
                Api.i.pendingOrderId != null
                    ? 'Sign in to pay. Your money stays locked until you check your item and show your code at the door.'
                    : 'Money locked. Not lost. Check your item, then show your code.',
                style: const TextStyle(fontSize: 16.5, height: 1.45, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 28),
              Text('I want to…', style: display(20)),
              const SizedBox(height: 12),
              _RoleCard(
                title: 'Shop',
                body: 'Pay safely for orders from any vendor',
                icon: Icons.shopping_bag_rounded,
                selected: role == 'buyer',
                onTap: () => setState(() => role = 'buyer'),
              ),
              _RoleCard(
                title: 'Sell',
                body: 'Create orders and get paid at the door',
                icon: Icons.storefront_rounded,
                selected: role == 'vendor',
                onTap: () => setState(() => role = 'vendor'),
              ),
              _RoleCard(
                title: 'Ride',
                body: 'Deliver, scan codes, get paid per drop',
                icon: Icons.two_wheeler_rounded,
                selected: role == 'rider',
                onTap: () => setState(() => role = 'rider'),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: role == null
                    ? const SizedBox(width: double.infinity)
                    : Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(color: DC.raised, borderRadius: BorderRadius.circular(26)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(role == 'vendor' ? 'Your business name' : 'Your name', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: name,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(hintText: role == 'vendor' ? 'e.g. Adunni Styles' : 'e.g. Tolu Adebayo'),
                          ),
                          const SizedBox(height: 14),
                          const Text('Phone number', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: phone,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => go(),
                            decoration: const InputDecoration(hintText: '0803 000 0000'),
                          ),
                          const SizedBox(height: 18),
                          BigButton(label: 'Get started', icon: Icons.arrow_forward_rounded, busy: busy, onPressed: go),
                        ]),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.title, required this.body, required this.icon, required this.selected, required this.onTap});
  final String title, body;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: selected ? DC.vault : DC.raised,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: selected ? DC.lime : DC.vaultSoft, borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: selected ? DC.vaultDeep : DC.vaultMid, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: display(22, color: selected ? Colors.white : DC.ink)),
                    const SizedBox(height: 2),
                    Text(body, style: TextStyle(color: selected ? Colors.white70 : DC.inkMuted, fontSize: 13.5)),
                  ]),
                ),
                Icon(selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: selected ? DC.lime : DC.inkMuted),
              ]),
            ),
          ),
        ),
      );
}
