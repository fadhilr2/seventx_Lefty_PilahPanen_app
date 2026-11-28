import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../flows.dart';

/// "Sesi: 12 bagus · 3 rusak · 1 belum yakin"; tap for the summary. Hidden while the session is empty.
class SessionBar extends StatelessWidget {
  /// For the black camera screen.
  final bool dark;
  const SessionBar({super.key, this.dark = false});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Session>().tally;
    if (t.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final fg = dark ? Colors.white : scheme.onSecondaryContainer;
    return Material(
      color: dark ? Colors.white12 : scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => openSummary(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inventory_2_outlined, color: fg, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(l.sessionBar(t.good, t.damaged, t.unsure),
                    style: TextStyle(color: fg, fontSize: 15), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: fg, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
