import 'package:flutter/material.dart';

import 'api.dart';
import 'screens/buyer.dart';
import 'screens/onboarding.dart';
import 'screens/rider.dart';
import 'screens/vendor.dart';
import 'theme.dart';
import 'widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.i.load();
  runApp(const DropCodeApp());
}

/// Web links look like /app/#/o/<orderId>. Opening one takes the buyer straight to checkout.
String? orderIdFromRoute(String? name) {
  if (name == null) return null;
  final m = RegExp(r'^/o/([A-Za-z0-9\-]+)').firstMatch(name);
  return m?.group(1);
}

class DropCodeApp extends StatelessWidget {
  const DropCodeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DropCode',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      onGenerateInitialRoutes: (initial) {
        final id = orderIdFromRoute(initial);
        if (id != null) Api.i.pendingOrderId = id;
        return [MaterialPageRoute(builder: (_) => const Root(), settings: const RouteSettings(name: '/'))];
      },
      onGenerateRoute: (settings) {
        final id = orderIdFromRoute(settings.name);
        if (id != null) {
          Api.i.pendingOrderId = id;
        }
        return MaterialPageRoute(builder: (_) => const Root(), settings: settings);
      },
    );
  }
}

/// Picks the right home for the signed-in role, and opens a pending order link.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  void initState() {
    super.initState();
    Api.i.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPending());
  }

  @override
  void dispose() {
    Api.i.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPending());
  }

  void _openPending() {
    final id = Api.i.pendingOrderId;
    final user = Api.i.user;
    if (id == null || user == null || !mounted) return;
    Api.i.pendingOrderId = null;
    if (user.role == 'buyer') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => CheckoutScreen(orderId: id)));
    } else if (user.role == 'vendor') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => VendorOrderScreen(orderId: id)));
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => RiderJobScreen(orderId: id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.i.user;
    if (u == null) return const OnboardingScreen();
    switch (u.role) {
      case 'vendor':
        return const VendorHome();
      case 'rider':
        return const RiderHome();
      default:
        return const BuyerHome();
    }
  }
}

/// Shared account sheet: who you are, sign out.
Future<void> showAccountSheet(BuildContext context) async {
  final u = Api.i.user!;
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    backgroundColor: DC.raised,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(u.name, style: display(26)),
          const SizedBox(height: 4),
          Text('${u.phone} · ${u.role[0].toUpperCase()}${u.role.substring(1)}', style: const TextStyle(color: DC.inkMuted)),
          const SizedBox(height: 20),
          BigButton(
            label: 'Sign out',
            outlined: true,
            icon: Icons.logout_rounded,
            onPressed: () async {
              Navigator.pop(ctx);
              await Api.i.signOut();
            },
          ),
        ]),
      ),
    ),
  );
}
