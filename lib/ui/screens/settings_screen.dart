import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../l10n/app_localizations.dart';
import 'onboarding_screen.dart';

/// Phase 1: correction export and clearing, and the guide. Phase 2 adds berry weight and prices.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? _count;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final n = await context.read<AppServices>().corrections.count();
    if (mounted) setState(() => _count = n);
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _export() async {
    final l = AppLocalizations.of(context);
    final log = context.read<AppServices>().corrections;
    setState(() => _busy = true);
    try {
      final zip = await log.exportZip(await getTemporaryDirectory());
      if (!mounted) return;
      if (zip == null) {
        _snack(l.settingsExportEmpty);
        return;
      }
      await SharePlus.instance.share(ShareParams(files: [XFile(zip.path, mimeType: 'application/zip')]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clear() async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.settingsClearConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.delete)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<AppServices>().corrections.clear();
    await _refresh();
    if (mounted) _snack(l.settingsCleared);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final hasAny = (_count ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: Text(l.settingsCorrections(_count ?? 0)),
          ),
          ListTile(
            leading: _busy
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ios_share),
            title: Text(l.settingsExport),
            subtitle: Text(l.settingsExportHint),
            enabled: !_busy,
            onTap: _export,
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(l.settingsClear),
            enabled: hasAny && !_busy,
            onTap: _clear,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: Text(l.settingsGuide),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OnboardingScreen())),
          ),
        ],
      ),
    );
  }
}
