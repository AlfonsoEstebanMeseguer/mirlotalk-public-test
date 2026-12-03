// "Offer a time slot": day, window From–To, level, proposals left. Others book
// a 30-min exam inside it and the time is agreed in the chat (D-046, D-087).
// Same validation as svc_offer_create so the button never lies.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/ui_sounds.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../home/home_screen.dart' show targetLevelProvider;
import 'agenda_common.dart';

/// Shows "Propose a time". Completes with true when an offer was published.
Future<bool?> showCreateOfferSheet(BuildContext context) => showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const CreateOfferSheet(),
    );

/// The "Propose a time" sheet of [showCreateOfferSheet].
class CreateOfferSheet extends ConsumerStatefulWidget {
  const CreateOfferSheet({super.key});
  @override
  ConsumerState<CreateOfferSheet> createState() => _CreateOfferSheetState();
}

class _CreateOfferSheetState extends ConsumerState<CreateOfferSheet> {
  late DateTime _day; // local midnight
  late TimeOfDay _from;
  late TimeOfDay _to;
  late Level _level;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(agendaClockProvider)();
    // From the next quarter hour (D-087), a 3-hour window by default.
    final next = AgendaRules.nextQuarter(now);
    _day = localDay(next);
    if (next.hour >= 23) {
      _day = _day.add(const Duration(days: 1));
      _from = const TimeOfDay(hour: 17, minute: 0);
    } else {
      _from = TimeOfDay(hour: next.hour, minute: next.minute);
    }
    final end = _from.hour * 60 + _from.minute + 180;
    _to = end >= 24 * 60 ? const TimeOfDay(hour: 23, minute: 45) : TimeOfDay(hour: end ~/ 60, minute: end % 60);
    _level = ref.read(targetLevelProvider);
  }

  /// [time] on the chosen day.
  DateTime _at(TimeOfDay time) => DateTime(_day.year, _day.month, _day.day, time.hour, time.minute);

  /// Lets the user pick the start ([from]) or end of the window, on the quarter-hour grid.
  Future<void> _pickTime(bool from) async {
    final picked = await showTimePicker(context: context, initialTime: from ? _from : _to);
    if (picked == null) return;
    // Quarter-hour grid, like the times people can book.
    final snapped = TimeOfDay(hour: picked.hour, minute: picked.minute - picked.minute % 15);
    setState(() => from ? _from = snapped : _to = snapped);
  }

  /// Lets the user pick a day beyond the quick ones, inside the horizon.
  Future<void> _pickOtherDay(DateTime today) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(AgendaRules.horizon - const Duration(days: 1)), // today counts as the first day
      initialDate: _day,
    );
    if (picked != null) setState(() => _day = DateTime(picked.year, picked.month, picked.day));
  }

  /// Publishes the offer and closes the sheet with `true`; a failure stays on
  /// the sheet as a snackbar.
  Future<void> _publish() async {
    setState(() => _busy = true);
    try {
      await ref.read(agendaRepositoryProvider)!.createOffer(_level, _at(_from), _at(_to));
      ref.read(uiSoundsProvider).play(UiSound.propose);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        showError(context, e);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = ref.watch(agendaClockProvider)();
    final today = localDay(now);
    final open = ref.watch(myOffersProvider).value?.length ?? 0;
    final left = AgendaRules.offersLeft(open);
    final error = AgendaRules.offerWindowError(_at(_from), _at(_to), now, ref.watch(myBusyTimesProvider));
    final quick = [for (var dayOffset = 0; dayOffset < 3; dayOffset++) today.add(Duration(days: dayOffset))];
    final isOther = !quick.contains(_day);
    final label = TextStyle(fontWeight: FontWeight.w600, color: palette.textPrimary);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.createMeeting, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: palette.textPrimary)),
          const SizedBox(height: 16),
          Text(l10n.dayField, style: label),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final day in quick) Pill(label: dayWord(context, day, now), selected: _day == day, onTap: () => setState(() => _day = day)),
            Pill(label: isOther ? dayWord(context, _day, now) : '${l10n.otherDay} ▾', selected: isOther, onTap: () => _pickOtherDay(today)),
          ]),
          const SizedBox(height: 16),
          Text(l10n.windowField, style: label),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: _TimeBox(label: l10n.fromField, value: _from, onTap: () => _pickTime(true))),
            const SizedBox(width: 12),
            Expanded(child: _TimeBox(label: l10n.toField, value: _to, onTap: () => _pickTime(false))),
          ]),
          const SizedBox(height: 6),
          Text(l10n.windowHint, style: TextStyle(fontSize: 12, color: palette.textSecondary)),
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(error == 'overlap' ? l10n.errorWindowOverlap : l10n.errorWindow, style: TextStyle(fontSize: 12, color: palette.danger)),
          ],
          const SizedBox(height: 16),
          Text(l10n.examLevelField, style: label),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final lv in Level.values) Pill(label: lv.code, selected: _level == lv, onTap: () => setState(() => _level = lv)),
          ]),
          const SizedBox(height: 16),
          Text(l10n.offersLeft(left), textAlign: TextAlign.center, style: TextStyle(color: left == 0 ? palette.danger : palette.textSecondary)),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy || error != null || left == 0 ? null : _publish,
            child: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l10n.publishOffer),
          ),
        ]),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({required this.label, required this.value, required this.onTap});
  final String label;
  final TimeOfDay value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(MaterialLocalizations.of(context).formatTimeOfDay(value, alwaysUse24HourFormat: true),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: palette.textPrimary)),
      ),
    );
  }
}
