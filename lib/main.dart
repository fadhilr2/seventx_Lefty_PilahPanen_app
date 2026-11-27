import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ui/screens/self_test_screen.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Penilai Stroberi',
      theme: ThemeData(colorSchemeSeed: Colors.red, useMaterial3: true),
      home: const _Home(),
    );
  }
}

/// Phase 0 placeholder home. The self-test is in debug and profile builds only.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Penilai Stroberi')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Fase 0'),
            if (!kReleaseMode) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const SelfTestScreen())),
                child: const Text('Self-test'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
