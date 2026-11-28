import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';

final _thousands = NumberFormat('#,##0', 'id');

/// 40000 -> "40.000"; null -> "".
String formatThousands(int? v) => v == null ? '' : _thousands.format(v);

/// "40.000" -> 40000; "" -> null. Anything but digits is ignored.
int? parseThousands(String s) => int.tryParse(s.replaceAll(RegExp(r'\D'), ''));

/// Rupiah as you type, with Indonesian thousands dots: "31000" shows as "31.000". Keeps the
/// cursor after the same digit, so editing in the middle works. At most 9 digits.
class ThousandsFormatter extends TextInputFormatter {
  static const maxDigits = 9;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > maxDigits) return oldValue;
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), ''); // no leading zeros
    if (digits.isEmpty) return const TextEditingValue();
    final text = formatThousands(int.parse(digits));
    // Digits before the cursor in the raw input -> the same position in the formatted text.
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    var before = newValue.text.substring(0, cursor).replaceAll(RegExp(r'\D'), '').length;
    before = before.clamp(0, digits.length);
    var pos = 0;
    for (var seen = 0; pos < text.length && seen < before; pos++) {
      if (RegExp(r'\d').hasMatch(text[pos])) seen++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: pos),
    );
  }
}

/// Asks for the farmer's own prices (Rp/kg). The boxes are empty with grey example hints: the app
/// ships no prices (plans/phase2.md). "Simpan" and "Lewati" both mark the first-time prompt as seen.
Future<void> showPriceSheet(BuildContext context) {
  final store = context.read<SettingsStore>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true, // never under the status bar when the keyboard pushes it up
    builder: (_) => _PriceSheet(store: store),
  );
}

/// The keyboard height when it's open (it already covers the navigation bar), otherwise the
/// navigation bar / gesture area at the bottom of the screen.
double _bottomInset(BuildContext context) {
  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
  return keyboard > 0 ? keyboard : MediaQuery.viewPaddingOf(context).bottom;
}

class _PriceSheet extends StatefulWidget {
  final SettingsStore store;
  const _PriceSheet({required this.store});

  @override
  State<_PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<_PriceSheet> {
  late final _fresh = TextEditingController(text: formatThousands(widget.store.priceFresh));
  late final _process = TextEditingController(text: formatThousands(widget.store.priceProcess));
  late final _grams = TextEditingController(text: widget.store.gramsPerBerry.round().toString());

  /// First-time prompt: "Lewati" (skip). Opened later to edit: "Batal" (cancel).
  late final bool _firstTime = !widget.store.pricePromptSeen;

  @override
  void dispose() {
    _fresh.dispose();
    _process.dispose();
    _grams.dispose();
    super.dispose();
  }

  Future<void> _close({required bool save}) async {
    final store = widget.store;
    final nav = Navigator.of(context);
    if (save) {
      await store.setPrices(fresh: parseThousands(_fresh.text), process: parseThousands(_process.text));
      // The weight can't be unset: an empty or zero box keeps the current value.
      final g = int.tryParse(_grams.text);
      if (g != null && g > 0) await store.setGramsPerBerry(g.toDouble());
    }
    await store.setPricePromptSeen();
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    InputDecoration deco(String label, String hint) =>
        InputDecoration(labelText: label, hintText: hint, prefixText: 'Rp ', border: const OutlineInputBorder());
    final digits = [ThousandsFormatter()];
    return SingleChildScrollView(
      child: Padding(
        // Keep the buttons above the keyboard when it's open, else above Android's navigation bar.
        padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + _bottomInset(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.priceSheetTitle, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l.priceSheetBody),
            const SizedBox(height: 16),
            TextField(
              key: const Key('priceFresh'),
              controller: _fresh,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: deco(l.priceFresh, l.priceFreshHint),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('priceProcess'),
              controller: _process,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: deco(l.priceProcess, l.priceProcessHint),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('gramsPerBerry'),
              controller: _grams,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              decoration: InputDecoration(
                labelText: l.weightDialogTitle,
                suffixText: 'g',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _close(save: false),
                    child: Text(_firstTime ? l.priceSkip : l.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(onPressed: () => _close(save: true), child: Text(l.priceSave)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
