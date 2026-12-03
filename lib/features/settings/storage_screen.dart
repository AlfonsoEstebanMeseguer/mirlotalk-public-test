// Settings › Storage (D-097): what the exam material and the profile photos
// take on the phone, and "Free up space", which keeps only what is still
// useful (storage_cleaner.dart): the next exams of my level and the photos of
// me, my chat partners and my companions.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/storage/cache_dir.dart';
import '../../core/storage/storage_cleaner.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../data/auth/auth_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/remote/server_calls.dart';
import '../exam/exam_prefetch.dart';
import '../home/home_screen.dart' show targetLevelProvider;

/// The cleaner over the app cache directory (tests point it elsewhere).
final storageCleanerProvider = FutureProvider<StorageCleaner>((ref) async => StorageCleaner(await appCacheDir()));

/// What the caches weigh now; invalidated after a clean-up.
final storageUsageProvider = FutureProvider.autoDispose<CacheUsage>((ref) async => (await ref.watch(storageCleanerProvider.future)).usage());

/// What a clean-up keeps: the exams the next sessions are expected to use and
/// the people whose photos I still see. `avatarsOf` is null when that list
/// cannot be read (offline): then every photo stays.
typedef CacheKeep = ({Set<String> exams, Set<String>? avatarsOf});

/// Reads [CacheKeep] when called (a function: the clean-up runs once per tap).
final cacheKeepProvider = Provider<Future<CacheKeep> Function()>((ref) => () async {
  final level = ref.read(targetLevelProvider);
  final client = withBackend((client) => client);
  final me = ref.read(authUserProvider).value?.id;
  var exams = <String>{};
  try {
    final index = await ref.read(contentIndexProvider.future);
    var history = <String, DateTime>{};
    if (client != null && me != null) {
      try {
        history = await myExamHistory(client, me);
      } catch (_) {
        // Offline: guess from the catalog order, as a first-time user.
      }
    }
    exams = {for (final entry in nextExamsFor(index, level, history)) entry.id};
  } catch (_) {
    // No index: nothing is known to be useful, so the exam files can all go.
  }
  Set<String>? avatarsOf;
  final agenda = ref.read(agendaRepositoryProvider);
  if (agenda != null && me != null) {
    try {
      final chats = await agenda.chats();
      final companions = await agenda.companions();
      avatarsOf = {
        me,
        for (final chat in chats)
          if (chat.partnerId case final String id) id,
        for (final companion in companions) companion.partnerId,
      };
    } catch (_) {
      avatarsOf = null;
    }
  }
  return (exams: exams, avatarsOf: avatarsOf);
    });

/// The Storage screen (see the file header).
class StorageScreen extends ConsumerStatefulWidget {
  const StorageScreen({super.key});

  @override
  ConsumerState<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends ConsumerState<StorageScreen> {
  bool _busy = false;

  Future<void> _free() async {
    setState(() => _busy = true);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    try {
      final keep = await ref.read(cacheKeepProvider)();
      final cleaner = await ref.read(storageCleanerProvider.future);
      final freed = await cleaner.clean(keepExams: keep.exams, keepAvatarsOf: keep.avatarsOf);
      ref.invalidate(storageUsageProvider);
      if (mounted) showFeedback(context, freed == 0 ? l10n.storageNothing : l10n.storageFreed(formatBytes(freed, locale)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final usage = ref.watch(storageUsageProvider).value;
    String size(int? bytes) => bytes == null ? '…' : formatBytes(bytes, locale);
    Widget row(Key key, IconData icon, String label, int? bytes, {bool bold = false}) => ListTile(
          key: key,
          leading: Icon(icon, color: palette.textSecondary),
          title: Text(label, style: bold ? AppType.headline.copyWith(color: palette.textPrimary) : null),
          trailing: Text(size(bytes), style: AppType.body.copyWith(color: palette.textSecondary)),
        );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.storageTitle)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        GroupedSection(children: [
          row(const Key('storage-exams'), AppIcons.books, l10n.storageExams, usage?.examBytes),
          row(const Key('storage-avatars'), AppIcons.image, l10n.storageAvatars, usage?.avatarBytes),
          row(const Key('storage-total'), AppIcons.database, l10n.storageTotal, usage?.totalBytes, bold: true),
        ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('storage-free'),
          onPressed: _busy ? null : _free,
          icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(AppIcons.broom, size: 20),
          label: Text(l10n.storageFree),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(l10n.storageExplain, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        ),
      ]),
    );
  }
}
