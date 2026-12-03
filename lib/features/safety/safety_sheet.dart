// "Reportar o bloquear a …" (D-044), reachable from the chat, the lobby, the
// exam, the feedback and the Agenda board. Plus the list of blocked users.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../data/safety/safety_repository.dart';
import '../../data/session/session_repository.dart';

/// Opens the sheet; returns true if the user blocked [name].
Future<bool> showSafetySheet(
  BuildContext context, {
  required String userId,
  required String name,
  required ReportContext where,
  String? sessionId,
  String? chatId,
}) async {
  final blocked = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _SafetySheet(userId: userId, name: name, where: where, sessionId: sessionId, chatId: chatId),
  );
  return blocked ?? false;
}

class _SafetySheet extends ConsumerStatefulWidget {
  const _SafetySheet({required this.userId, required this.name, required this.where, this.sessionId, this.chatId});
  final String userId;
  final String name;
  final ReportContext where;
  final String? sessionId;
  final String? chatId;
  @override
  ConsumerState<_SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends ConsumerState<_SafetySheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  bool _alsoBlock = true;
  bool _busy = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  /// Runs [action] (report and/or block), then closes the sheet with [blocked]
  /// and confirms with [done]; a failure is shown as a snackbar.
  Future<void> _run(Future<void> Function(SafetyRepository repo) action, String done, {bool blocked = false}) async {
    final repo = ref.read(safetyRepositoryProvider);
    if (repo == null) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await action(repo);
      ref.invalidate(blockedUsersProvider);
      if (!mounted) return;
      Navigator.of(context).pop(blocked);
      messenger.showSnackBar(feedbackSnackBar(done, kind: FeedbackKind.done));
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(feedbackSnackBar(errorText(l10n, e), kind: FeedbackKind.error));
    }
  }

  /// Blocks without reporting, after a confirmation.
  Future<void> _blockOnly() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.blockTitle(widget.name)),
        content: Text(l10n.blockBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(l10n.cancelLabel)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: context.palette.danger, foregroundColor: context.palette.onDanger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.blockAction),
          ),
        ],
      ),
    );
    if (ok == true) await _run((r) => r.block(widget.userId), l10n.blockedDone(widget.name), blocked: true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final reasons = {
      // Sabotage needs the session it happened in (D-051): first, when there is one.
      if (widget.sessionId != null) ...{
        ReportReason.silent: l10n.reasonSilent,
        ReportReason.mocking: l10n.reasonMocking,
        ReportReason.noise: l10n.reasonNoise,
        ReportReason.quit: l10n.reasonQuit,
        ReportReason.controlAbuse: l10n.reasonControlAbuse,
      },
      ReportReason.harassment: l10n.reasonHarassment,
      ReportReason.sexual: l10n.reasonSexual,
      ReportReason.hate: l10n.reasonHate,
      ReportReason.minorSafety: l10n.reasonMinor,
      ReportReason.spam: l10n.reasonSpam,
      ReportReason.noShow: l10n.reasonNoShow,
      ReportReason.other: l10n.reasonOther,
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.reportTitle(widget.name), style: AppType.title2.copyWith(color: palette.textPrimary)),
          const SizedBox(height: 6),
          Text(l10n.reportIntro(widget.name), style: AppType.subhead.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final MapEntry(key: r, value: label) in reasons.entries)
              ChoiceChip(key: Key('report-${r.wire}'), label: Text(label), selected: _reason == r, onSelected: (_) => setState(() => _reason = r)),
          ]),
          const SizedBox(height: 14),
          TextField(
            key: const Key('report-details'),
            controller: _details,
            maxLength: 1000,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(hintText: l10n.reportDetailsHint),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _alsoBlock,
            onChanged: (v) => setState(() => _alsoBlock = v),
            title: Text(l10n.alsoBlock(widget.name), style: AppType.body.copyWith(color: palette.textPrimary)),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('report-send'),
            style: FilledButton.styleFrom(backgroundColor: palette.danger, foregroundColor: palette.onDanger),
            onPressed: _busy || _reason == null
                ? null
                : () => _run((r) async {
                      await r.report(widget.userId, _reason!,
                          details: _details.text, context: widget.where, sessionId: widget.sessionId, chatId: widget.chatId);
                      if (_alsoBlock) await r.block(widget.userId);
                    }, l10n.reportSent, blocked: _alsoBlock),
            child: Text(l10n.reportSend),
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('block-only'),
            style: TextButton.styleFrom(foregroundColor: palette.textSecondary),
            onPressed: _busy ? null : _blockOnly,
            child: Text(l10n.blockOnly(widget.name)),
          ),
        ]),
      ),
    );
  }
}

/// Settings > Blocked users.
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final l10n = context.l10n;
    final list = ref.watch(blockedUsersProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.blockedUsers)),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.errorGeneric)),
        data: (ids) => ids.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(l10n.noBlockedUsers, textAlign: TextAlign.center, style: AppType.body.copyWith(color: palette.textSecondary))))
            : ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
                GroupedSection(dividerIndent: 16, children: [
                  for (final id in ids)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
                      child: Row(children: [
                        Expanded(
                          child: FutureBuilder(
                            future: ref.read(sessionRepositoryProvider)?.publicProfile(id),
                            builder: (_, snap) => Text(snap.data?.username ?? l10n.aPartner, style: AppType.headline.copyWith(color: palette.textPrimary)),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await ref.read(safetyRepositoryProvider)?.unblock(id);
                            ref.invalidate(blockedUsersProvider);
                          },
                          child: Text(l10n.unblockAction),
                        ),
                      ]),
                    ),
                ]),
              ]),
      ),
    );
  }
}
