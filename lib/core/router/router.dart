import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../data/auth/auth_repository.dart';
import '../telemetry/telemetry.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/account.dart' show MyProfile;
import '../../domain/exam/models.dart';
import '../../features/auth/login_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/matchmaking/matchmaking_controller.dart';
import '../../features/matchmaking/search_screen.dart';
import '../../features/session/session_screen.dart';
import '../../features/exam/widgets/exam_widgets.dart' show formatMs;
import '../theming/palette.dart';
import '../theming/tokens.dart';
import '../ui/kit.dart';
import '../ui/motion.dart';
import '../ui/ui_sounds.dart';
import '../config/env.dart';
import '../../features/agenda/agenda_screen.dart';
import '../../features/agenda/agenda_common.dart' show agendaLiveProvider, unreadTotalProvider, UnreadBadge;
import '../../features/agenda/chat_screen.dart';
import '../../features/chat/chats_screen.dart';
import '../../features/exam/practice_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/home/mirlo_home.dart' show mirloPaletteProvider, mirloText;
import '../../features/profile/profile_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/settings/account_screen.dart';
import '../../features/settings/appearance_screen.dart';
import '../../features/settings/notifications_screen.dart';
import '../../features/settings/storage_screen.dart';
import '../../features/settings/help_screen.dart';
import '../../features/settings/about_screen.dart';
import '../../features/settings/next_goals_screen.dart';
import '../../features/settings/language_screen.dart';
import '../../features/legal/legal_screen.dart';
import '../../features/legal/terms_update_screen.dart';
import '../../features/safety/safety_sheet.dart';
import '../l10n/l10n.dart';

/// Where the session says the user must be, or null to stay. Pure: tested
/// without widgets. `hasBackend == false` is offline practice: no gate at all.
String? gateRedirect({
  required bool hasBackend,
  required AsyncValue<Object?> user,
  required AsyncValue<Object?> profile,
  required String location,
}) {
  if (!hasBackend) return null;
  // The Terms and the Privacy Policy are readable by anyone, signed in or not.
  if (location.startsWith('/legal/')) return null;
  const gateRoutes = {'/login', '/onboarding', '/loading', '/terms-update'};
  if (user.isLoading && !user.hasValue) return location == '/loading' ? null : '/loading';
  if (user.value == null) return location == '/login' ? null : '/login';
  if (profile.isLoading && !profile.hasValue) return location == '/loading' ? null : '/loading';
  // Right after signing in (password, sign-up code or reset code) the profile
  // reloads but still holds the signed-out `null`: that is not "no profile yet",
  // so wait instead of flashing the onboarding. Someone already onboarding stays.
  if (profile.isLoading && profile.value == null && location != '/onboarding') return location == '/loading' ? null : '/loading';
  if (profile.hasError) return null; // keep the user where they are; the screen shows the error
  if (profile.value == null) return location == '/onboarding' ? null : '/onboarding';
  // Newer Terms / Privacy Policy than the ones accepted: nothing else until accepted.
  final myProfile = profile.value;
  if (myProfile is MyProfile && myProfile.needsTermsUpdate) return location == '/terms-update' ? null : '/terms-update';
  // Mirlo (matching and proposing) is the home of the app again (D-085).
  return gateRoutes.contains(location) ? '/' : null;
}

/// The app's [GoRouter]. It re-runs its redirect whenever the signed-in user or
/// their profile changes, so the gates (login, onboarding, terms) always hold.
/// One per navigator (the root one and each tab's): an observer can only
/// watch one navigator. Route arguments (ids) never reach Sentry.
NavigatorObserver _screenObserver() => SentryNavigatorObserver(routeNameExtractor: Telemetry.routeWithoutArguments);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authUserProvider, (_, _) => refresh.value++);
  ref.listen(myProfileProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);
  return GoRouter(
    // Mirlo is home (D-085), online or not.
    initialLocation: '/',
    refreshListenable: refresh,
    // Screen load times; pages are named by route pattern, never ids (docs/OBSERVABILITY.md).
    observers: [_screenObserver()],
    redirect: (context, state) => gateRedirect(
      hasBackend: Env.fromDefines.hasBackend,
      user: ref.read(authUserProvider),
      profile: ref.read(myProfileProvider),
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/terms-update', builder: (_, _) => const TermsUpdateScreen()),
      GoRoute(path: '/loading', builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator()))),
      // Tabs keep their state (StatefulShellRoute, as in the vault).
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _TabsScaffold(shell: shell),
        branches: [
          // D-085: Mirlo (home: find a partner, propose a time, practise),
          // Agenda (people's proposals and mine), Chat (my exams' conversations).
          StatefulShellBranch(observers: [_screenObserver()], routes: [GoRoute(
              path: '/',
              builder: (_, state) => HomeScreen(openCreate: state.uri.queryParameters['create'] == '1'),
            )]),
          StatefulShellBranch(observers: [_screenObserver()], routes: [GoRoute(path: '/agenda', builder: (_, _) => const AgendaScreen())]),
          StatefulShellBranch(observers: [_screenObserver()], routes: [GoRoute(
              path: '/chats',
              builder: (_, state) => ChatsScreen(invite: state.uri.queryParameters['invite']),
            )]),
          StatefulShellBranch(observers: [_screenObserver()], routes: [GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen())]),
          StatefulShellBranch(observers: [_screenObserver()], routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())]),
        ],
      ),
      // Full screen, outside the tabs: no bottom bar and no ads during the exam.
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(
        path: '/legal/:doc',
        builder: (_, state) => LegalScreen(doc: state.pathParameters['doc'] == 'privacy' ? LegalDoc.privacy : LegalDoc.terms),
      ),
      GoRoute(path: '/blocked', builder: (_, _) => const BlockedUsersScreen()),
      GoRoute(path: '/settings/account', builder: (_, _) => const AccountScreen()),
      GoRoute(path: '/settings/appearance', builder: (_, _) => const AppearanceScreen()),
      GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/settings/storage', builder: (_, _) => const StorageScreen()),
      GoRoute(path: '/settings/help', builder: (_, _) => const HelpScreen()),
      GoRoute(path: '/settings/about', builder: (_, _) => const AboutScreen()),
      GoRoute(path: '/settings/next-goals', builder: (_, _) => const NextGoalsScreen()),
      GoRoute(path: '/settings/language', builder: (_, _) => const LanguageScreen()),
      GoRoute(path: '/chat/:id', builder: (_, state) => ChatScreen(chatId: state.pathParameters['id']!)),
      GoRoute(path: '/session/:id', builder: (_, state) => SessionScreen(sessionId: state.pathParameters['id']!)),
      GoRoute(
        path: '/practice/:level',
        builder: (_, state) => PracticeScreen(
          level: LevelCode.parse(state.pathParameters['level']!),
          role: state.uri.queryParameters['role'] == 'B' ? Role.b : Role.a,
          skipToMs: int.tryParse(state.uri.queryParameters['at'] ?? '') ?? 0,
          vip: state.uri.queryParameters['vip'] == '1',
        ),
      ),
    ],
  );
});

class _TabsScaffold extends ConsumerWidget {
  const _TabsScaffold({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final m = ref.watch(matchmakingProvider);
    // The Chat tab's badge: unread messages over every chat, kept live (D-085).
    ref.watch(agendaLiveProvider);
    final unread = ref.watch(unreadTotalProvider);
    return Scaffold(
      // The tab bar floats (glass) over the content, which scrolls under it.
      extendBody: true,
      body: Column(children: [
        // Still searching while browsing the tabs ("We'll keep searching meanwhile").
        if (m.searching)
          Material(
            color: palette.brand,
            child: SafeArea(
              bottom: false,
              child: InkWell(
                onTap: () => context.go('/search'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(children: [
                    SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: palette.onBrand)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.searchingBanner(formatMs(DateTime.now().difference(m.startedAt ?? DateTime.now()).inMilliseconds)),
                        style: AppType.headline.copyWith(color: palette.onBrand, fontSize: 15),
                      ),
                    ),
                    Icon(AppIcons.caretRight, color: palette.onBrand, size: 18),
                  ]),
                ),
              ),
            ),
          ),
        // Under the banner the pages must not pad for the status bar again.
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: m.searching, child: shell)),
      ]),
      bottomNavigationBar: GlassTabBar(
        index: shell.currentIndex,
        onSelect: (i) {
          // The Part 2 photo's sound family for every tab change (D-086).
          if (i != shell.currentIndex) ref.read(uiSoundsProvider).play(UiSound.select);
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
        badges: {2: unread},
        items: [
          (AppIcons.mirlo, AppIcons.mirloOn, l10n.tabMirlo),
          (AppIcons.agenda, AppIcons.agendaOn, l10n.tabAgenda),
          (AppIcons.chat, AppIcons.chatOn, l10n.tabChat),
          (AppIcons.profile, AppIcons.profileOn, l10n.tabProfile),
          (AppIcons.settings, AppIcons.settingsOn, l10n.tabSettings),
        ],
      ),
    );
  }
}

/// Floating glass tab bar: a capsule of material over the content, which
/// scrolls under it. The selection is a soft pill that slides to the chosen tab
/// on a spring (from wherever it is, so quick taps redirect it), and each tab
/// answers the finger on touch-down.
class GlassTabBar extends ConsumerWidget {
  const GlassTabBar({super.key, required this.index, required this.onSelect, required this.items, this.badges = const {}});
  final int index;
  final ValueChanged<int> onSelect;
  final List<(IconData, IconData, String)> items;

  /// A count over a tab's icon (the Chat tab's unread messages); 0 = none.
  final Map<int, int> badges;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    // The reference's bar (D-111): a dark floating capsule, the chosen tab in
    // violet with a line under it that slides on a spring.
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: p.tabBar,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: p.tabBorder),
            boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 20, offset: Offset(0, 8))],
          ),
          child: LayoutBuilder(builder: (context, box) {
            final slot = box.maxWidth / items.length;
            return Stack(children: [
              SpringValue(
                value: index.toDouble(),
                builder: (context, at, _) => PositionedDirectional(
                  start: at * slot + slot * 0.18,
                  width: slot * 0.64,
                  bottom: 0,
                  height: 4,
                  child: DecoratedBox(decoration: BoxDecoration(color: p.tabActive, borderRadius: BorderRadius.circular(2))),
                ),
              ),
              Row(children: [
                for (final (i, (icon, iconOn, label)) in items.indexed)
                  Expanded(
                    child: Pressable(
                      key: Key('tab-$i'),
                      semanticLabel: (badges[i] ?? 0) > 0 ? '$label, ${context.l10n.unreadMessages(badges[i]!)}' : label,
                      selected: i == index,
                      pressedScale: 0.92,
                      onTap: () => onSelect(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Stack(clipBehavior: Clip.none, children: [
                          Icon(i == index ? iconOn : icon, size: 25, color: i == index ? p.tabActive : p.tabIcon),
                          if ((badges[i] ?? 0) > 0)
                            PositionedDirectional(
                              end: -12,
                              top: -6,
                              child: ExcludeSemantics(child: UnreadBadge(key: Key('tab-badge-$i'), count: badges[i]!, size: 18)),
                            ),
                        ]),
                        const SizedBox(height: 3),
                        FittedBox(
                          child: Text(label, style: mirloText(12.5, FontWeight.w600, i == index ? p.tabActive : p.muted)),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ]);
          }),
        ),
      ),
    );
  }
}
