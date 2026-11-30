import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/revenue.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../flows.dart';
import '../screens/summary_screen.dart' show formatKg, formatRp;
import '../theme.dart';

/// Home: the running session at a glance (counts, kg, the gain from sorting); tap for the summary.
class SessionCard extends StatelessWidget {
  const SessionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = context.watch<Session>().tally;
    final store = context.watch<SettingsStore>();
    final e = estimate(t,
        gramsPerBerry: store.gramsPerBerry, priceFresh: store.priceFresh, priceProcess: store.priceProcess);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSummary(context),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.inventory_2_outlined, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l.homeSessionTitle, style: text.titleMedium)),
                  Icon(Icons.chevron_right, color: muted),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: SessionCount(colour: VerdictColors.good, label: l.verdictGood, count: t.good)),
                  Expanded(
                      child: SessionCount(colour: VerdictColors.damaged, label: l.verdictDamaged, count: t.damaged)),
                  Expanded(child: SessionCount(colour: VerdictColors.unsure, label: l.outcomeUnsure, count: t.unsure)),
                ],
              ),
              const SizedBox(height: 12),
              if (t.isEmpty) ...[
                Text(l.homeSessionEmpty, style: text.bodyLarge),
                Text(l.homeSessionHint, style: text.bodyMedium?.copyWith(color: muted)),
              ] else ...[
                Text('± ${formatKg(e.kgTotal)} kg', style: text.bodyLarge),
                if (e.rpGain != null)
                  Text(l.homeSessionGain(formatRp(e.rpGain!)),
                      style: text.titleMedium?.copyWith(color: Brand.amberText)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One big count with a dot in its verdict colour.
class SessionCount extends StatelessWidget {
  final Color colour;
  final String label;
  final int count;
  const SessionCount({super.key, required this.colour, required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$count', style: text.headlineMedium?.copyWith(color: colour)),
        Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(child: Text(label, style: text.bodyMedium, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ],
    );
  }
}
