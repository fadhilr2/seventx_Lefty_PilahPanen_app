import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/revenue.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../theme.dart';
import '../widgets/price_sheet.dart';

final _rp = NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0);
final _kg = NumberFormat('#,##0.###', 'id');

String formatRp(double v) => _rp.format(v.round());
String formatKg(double v) => _kg.format(v);

/// Session counts, kg, the revenue estimate (with the farmer's own prices) and advice.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  @override
  void initState() {
    super.initState();
    // First time with no prices: ask once (skippable). Later, the "Isi harga" card does it.
    final store = context.read<SettingsStore>();
    if (!store.hasPrices && !store.pricePromptSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showPriceSheet(context);
      });
    }
  }

  Future<void> _newSession() async {
    final l = AppLocalizations.of(context);
    final session = context.read<Session>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.summaryNewSessionConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.summaryNewSession)),
        ],
      ),
    );
    if (ok == true) await session.reset();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.watch<Session>().tally;
    final store = context.watch<SettingsStore>();
    final e = estimate(t,
        gramsPerBerry: store.gramsPerBerry, priceFresh: store.priceFresh, priceProcess: store.priceProcess);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.summaryTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (t.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(l.summaryEmpty, style: text.titleMedium, textAlign: TextAlign.center),
              )
            else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      _CountRow(icon: Icons.check_circle, colour: _good, label: l.verdictGood, count: t.good,
                          kg: formatKg(e.kgGood), advice: l.summaryAdviceGood),
                      const Divider(indent: 16, endIndent: 16),
                      _CountRow(icon: Icons.warning_rounded, colour: _damaged, label: l.verdictDamaged, count: t.damaged,
                          kg: formatKg(e.kgDamaged), advice: l.summaryAdviceDamaged),
                      if (t.unsure > 0) ...[
                        const Divider(indent: 16, endIndent: 16),
                        _CountRow(icon: Icons.help_outline, colour: VerdictColors.unsure, label: l.outcomeUnsure,
                            count: t.unsure, kg: null, advice: l.summaryAdviceUnsure),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(l.summaryKgNote(formatKg(store.gramsPerBerry)), style: text.bodySmall),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text(l.summaryRevenueTitle, style: text.titleLarge)),
                  IconButton(
                    tooltip: l.summaryEditTooltip,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showPriceSheet(context),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (e.hasPrices)
                _Revenue(e,
                    assumptions: l.summaryAssumptions(formatRp(store.priceFresh!.toDouble()),
                        formatRp(store.priceProcess!.toDouble()), formatKg(store.gramsPerBerry)))
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.summaryPricesMissing, style: text.titleMedium),
                        const SizedBox(height: 12),
                        FilledButton.tonal(onPressed: () => showPriceSheet(context), child: Text(l.summaryPricesButton)),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: t.isEmpty ? null : _newSession,
              icon: const Icon(Icons.restart_alt),
              label: Text(l.summaryNewSession),
            ),
          ],
        ),
      ),
    );
  }
}

const _good = VerdictColors.good;
const _damaged = VerdictColors.damaged;

class _CountRow extends StatelessWidget {
  final IconData icon;
  final Color colour;
  final String label;
  final int count;
  final String? kg;
  final String advice;
  const _CountRow(
      {required this.icon,
      required this.colour,
      required this.label,
      required this.count,
      required this.kg,
      required this.advice});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      leading: Icon(icon, color: colour, size: 36),
      title: Text('$label: $count', style: text.titleLarge?.copyWith(color: colour, fontWeight: FontWeight.bold)),
      subtitle: Text(kg == null ? advice : '± $kg kg · $advice', style: text.bodyMedium),
    );
  }
}

class _Revenue extends StatelessWidget {
  final RevenueEstimate e;

  /// What the numbers are based on: the farmer's prices and the berry weight.
  final String assumptions;
  const _Revenue(this.e, {required this.assumptions});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    Widget line(String label, double v, {TextStyle? style}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: text.bodyLarge)),
              Text(formatRp(v), style: style ?? text.titleMedium),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            line(l.summarySorted, e.rpSorted!, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            line(l.summaryUnsorted, e.rpUnsorted!),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: BoxDecoration(color: VerdictColors.goodContainer, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  line(l.summaryGain, e.rpGain!,
                      style: text.titleLarge?.copyWith(color: _good, fontWeight: FontWeight.bold)),
                  if (e.rpGainPerKg != null)
                    Text(l.summaryGainPerKg(formatRp(e.rpGainPerKg!)),
                        style: text.titleMedium?.copyWith(color: _good), textAlign: TextAlign.center),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(assumptions, style: text.bodySmall)),
                TextButton(onPressed: () => showPriceSheet(context), child: Text(l.summaryEdit)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
