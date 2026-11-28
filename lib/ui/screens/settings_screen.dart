import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/price_sheet.dart';
import 'onboarding_screen.dart';
import 'summary_screen.dart' show formatKg, formatRp;

/// Revenue settings (berry weight, the farmer's prices), correction export and clearing, the guide.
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
    final store = context.watch<SettingsStore>();
    final hasAny = (_count ?? 0) > 0;
    String price(int? v) => v == null ? l.settingsNotSet : '${formatRp(v.toDouble())} / kg';
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(l.settingsRevenueHeader,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
          ),
          ListTile(
            leading: const Icon(Icons.scale_outlined),
            title: Text(l.settingsWeight),
            subtitle: Text('${formatKg(store.gramsPerBerry)} g'),
            onTap: () => showPriceSheet(context),
          ),
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: Text(l.priceFresh),
            subtitle: Text(price(store.priceFresh)),
            onTap: () => showPriceSheet(context),
          ),
          ListTile(
            leading: const Icon(Icons.blender_outlined),
            title: Text(l.priceProcess),
            subtitle: Text(price(store.priceProcess)),
            onTap: () => showPriceSheet(context),
          ),
          const Divider(),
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
