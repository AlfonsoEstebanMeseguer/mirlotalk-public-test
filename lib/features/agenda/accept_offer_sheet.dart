// "Book this slot" (D-046): the slot was tapped on the board card; this
// confirms it. Booking makes the meeting confirmed for both. Returns the chat id.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../profile/avatar/user_avatar.dart';
import 'agenda_common.dart';

/// Shows the sheet that books [at] in [offer]. Completes with the new chat id,
/// or null when the user closes it without booking.
Future<String?> showBookSlotSheet(BuildContext context, Offer offer, DateTime at) => showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BookSlotSheet(offer: offer, at: at),
    );

/// "Book this slot": the confirmation sheet of [showBookSlotSheet].
class BookSlotSheet extends ConsumerStatefulWidget {
  const BookSlotSheet({super.key, required this.offer, required this.at});
  final Offer offer;
  final DateTime at;
  @override
  ConsumerState<BookSlotSheet> createState() => _BookSlotSheetState();
}

class _BookSlotSheetState extends ConsumerState<BookSlotSheet> {
  bool _busy = false;

  /// Books the slot and closes the sheet with the new chat id; a failure stays
  /// on the sheet as a snackbar.
  Future<void> _book() async {
    setState(() => _busy = true);
    try {
      final booking = await ref.read(agendaRepositoryProvider)!.accept(widget.offer.id, widget.at);
      if (mounted) Navigator.of(context).pop(booking.chatId);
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
    final offer = widget.offer;
    final now = ref.watch(agendaClockProvider)();
    final name = offer.creatorName ?? l10n.deletedUser;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            UserAvatar(name: name, userId: offer.creatorId, avatarKey: offer.creatorAvatarKey, size: 48),
            const SizedBox(width: 12),
            Expanded(child: Text(l10n.bookTitle(offer.level.code, name), style: AppType.title2.copyWith(color: palette.textPrimary))),
          ]),
          const SizedBox(height: 16),
          Text(whenText(context, widget.at, now), style: AppType.timer.copyWith(fontSize: 26, color: palette.textPrimary)),
          Text(l10n.meetingLength, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
          const SizedBox(height: 12),
          Text(l10n.bookHint, style: AppType.body.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 18),
          FilledButton(
            key: const Key('book-slot'),
            onPressed: _busy ? null : _book,
            child: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l10n.bookThisSlot),
          ),
        ]),
      ),
    );
  }
}
