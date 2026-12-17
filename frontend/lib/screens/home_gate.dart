import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../core/reception_tokens.dart';
import '../utils/enums.dart';
import 'auth/login_screen.dart';
import 'call_center/call_center_home.dart';
import 'reception/reception_home.dart';

class HomeGate extends StatelessWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    if (auth.bootstrapping) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!auth.isLoggedIn) {
      return const LoginScreen();
    }

    return switch (auth.user!.role) {
      UserRole.callCenter => const CallCenterHome(),
      UserRole.reception => const ReceptionHome(),
      _ => _ComingSoonRole(roleLabel: auth.user!.role.label),
    };
  }
}

class _ComingSoonRole extends StatelessWidget {
  const _ComingSoonRole({required this.roleLabel});

  final String roleLabel;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthController>();
    return Scaffold(
      backgroundColor: ReceptionTokens.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'واجهة $roleLabel قيد التطوير',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: ReceptionTokens.navy,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'جاهز حالياً: الكول سنتر + الاستقبال',
              style: TextStyle(color: ReceptionTokens.navy),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: auth.logout,
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
  }
}
