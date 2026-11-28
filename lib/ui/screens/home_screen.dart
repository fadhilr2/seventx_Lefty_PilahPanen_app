import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../flows.dart';
import '../widgets/session_bar.dart';
import 'onboarding_screen.dart';
import 'self_test_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final big = FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), textStyle: const TextStyle(fontSize: 20));
    return Scaffold(
      appBar: AppBar(
        title: Text(l.homeTitle),
        actions: [
          IconButton(
            tooltip: l.guide,
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OnboardingScreen())),
          ),
          IconButton(
            tooltip: l.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.eco_outlined, size: 96, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(l.homeSubtitle, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              const Center(child: SessionBar()),
              const Spacer(),
              FilledButton.icon(
                style: big,
                icon: const Icon(Icons.photo_camera_outlined, size: 28),
                label: Text(l.homeCamera),
                onPressed: () => openCamera(context),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                style: big,
                icon: const Icon(Icons.photo_library_outlined, size: 28),
                label: Text(l.homeGallery),
                onPressed: () => openGallery(context),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64), textStyle: const TextStyle(fontSize: 18)),
                icon: const Icon(Icons.collections_outlined, size: 26),
                label: Text(l.homeBatch),
                onPressed: () => openBatch(context),
              ),
              if (!kReleaseMode) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SelfTestScreen())),
                  child: const Text('Self-test (dev)'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
