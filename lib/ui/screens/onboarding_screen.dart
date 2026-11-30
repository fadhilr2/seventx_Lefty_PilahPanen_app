import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../l10n/app_localizations.dart';
import 'home_screen.dart';

/// Three tips before the first photo. Icons only: no photos (and never Mahendra images).
class OnboardingScreen extends StatefulWidget {
  /// On first run, "Mulai" replaces this screen with home; when reopened, it just closes.
  final bool firstRun;
  const OnboardingScreen({super.key, this.firstRun = false});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final services = context.read<AppServices>();
    await services.settings.setOnboardingSeen();
    if (!mounted) return;
    if (widget.firstRun) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const HomeScreen()));
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cards = [
      (Icons.looks_one_outlined, l.onboardingTitle1, l.onboardingBody1),
      (Icons.wb_sunny_outlined, l.onboardingTitle2, l.onboardingBody2),
      (Icons.crop_free, l.onboardingTitle3, l.onboardingBody3),
    ];
    final last = _index == cards.length - 1;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: widget.firstRun ? null : AppBar(title: Text(l.guide)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final (icon, title, body) in cards)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 168,
                            height: 168,
                            decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                            child: Icon(icon, size: 88, color: scheme.primary),
                          ),
                          const SizedBox(height: 32),
                          Text(title, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          Text(body, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < cards.length; i++)
                  Container(
                    margin: const EdgeInsets.all(4),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _index ? scheme.primary : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: last
                      ? _finish
                      : () => _page.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                  child: Text(last ? l.onboardingStart : l.onboardingNext, style: const TextStyle(fontSize: 18)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
