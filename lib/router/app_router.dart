import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/features/ai/pages/ai_conversations_page.dart';
import 'package:rbwa/features/library/library_drawer_key.dart';
import 'package:rbwa/features/library/library_page.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/reader_page.dart';
import 'package:rbwa/features/search/search_page.dart';
import 'package:rbwa/features/settings/settings_page.dart';
import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/platform/platform_host.dart';

/// Which top-level destination the shell is currently wrapping.
///
/// Derived from the navigation URI, not `GoRouterState.matchedLocation`: the
/// shell route carries no path of its own, so its `matchedLocation` stays at
/// the parent prefix ('/') and can never distinguish the child page. That
/// made the title bar always read 智阅 and hid the back button, leaving
/// desktop users with no in-app way out of the reader.
enum ShellDestination { library, reader, aiChat, search, settings }

ShellDestination shellDestinationFor(String location) {
  if (location.startsWith('/reader')) return ShellDestination.reader;
  if (location.startsWith('/ai-chat')) return ShellDestination.aiChat;
  if (location.startsWith('/search')) return ShellDestination.search;
  if (location.startsWith('/settings')) return ShellDestination.settings;
  return ShellDestination.library;
}

/// Title-bar text and back affordance for [location].
({String title, bool showBack}) titleBarInfoFor(
  String location, {
  String? bookTitle,
}) {
  final destination = shellDestinationFor(location);
  final trimmedTitle = bookTitle?.trim();
  final title = switch (destination) {
    ShellDestination.reader => (trimmedTitle == null || trimmedTitle.isEmpty)
        ? '阅读器'
        : trimmedTitle,
    _ => '智阅',
  };
  return (title: title, showBack: destination != ShellDestination.library);
}

/// Application routes (FEATURES §2/3 + §8.1 navigation).
///
/// A [ShellRoute] hosts the frameless title bar around all top-level
/// destinations (library / reader / AI conversations / settings). Because
/// the shell builder runs inside the Router's Navigator on every
/// navigation, it always reflects the current route: the reader shows the
/// book title and a back button, other routes show the app name
/// (FEATURES 8.1 "居中显示当前书名").
final appRouter = GoRouter(
  initialLocation: '/library',
  routes: [
    ShellRoute(
      builder: (context, state, child) {
        final location = state.uri.toString();
        return Column(
          children: [
            Consumer(
              builder: (context, ref, _) {
                final destination = shellDestinationFor(location);
                final isReader = destination == ShellDestination.reader;
                // The reader owns its chrome on touch platforms: the phone
                // top bar already carries back + title + page indicator.
                // Letting the shell draw its own bar too produced two stacked
                // title rows on Android.
                if (isReader && PlatformHost.current.touch) {
                  return const SizedBox.shrink();
                }
                final bookTitle =
                    isReader ? ref.watch(viewerProvider).book?.title : null;
                final info =
                    titleBarInfoFor(location, bookTitle: bookTitle);
                final width = MediaQuery.sizeOf(context).width;
                final compact = isCompactWidth(width);
                final tablet = PlatformHost.current.tabletLayout(width);
                final showMenu =
                    destination == ShellDestination.library && compact;
                final tabletLibrary =
                    destination == ShellDestination.library && tablet;
                return AppTitleBar(
                  title: info.title,
                  showBack: info.showBack,
                  onMenu: showMenu
                      ? () => ref
                          .read(libraryScaffoldKeyProvider)
                          .currentState
                          ?.openDrawer()
                      : null,
                  trailing: tabletLibrary
                      ? IconButton(
                          tooltip: '书库分类',
                          icon: const Icon(LucideIcons.panelLeftOpen, size: 20),
                          onPressed: () {
                            final state = ref
                                .read(libraryScaffoldKeyProvider)
                                .currentState;
                            if (state == null) return;
                            if (state.isDrawerOpen) {
                              state.closeDrawer();
                            } else {
                              state.openDrawer();
                            }
                          },
                        )
                      : null,
                );
              },
            ),
            Expanded(child: child),
          ],
        );
      },
      routes: [
        GoRoute(
          path: '/library',
          name: 'library',
          builder: (context, state) => const LibraryPage(),
        ),
        GoRoute(
          path: '/reader/:bookId',
          name: 'reader',
          builder: (context, state) {
            final id = int.tryParse(state.pathParameters['bookId'] ?? '') ?? 0;
            return ReaderPage(bookId: id);
          },
        ),
        GoRoute(
          path: '/ai-chat',
          name: 'ai-chat',
          builder: (context, state) => const AiConversationsPage(),
        ),
        GoRoute(
          path: '/search',
          name: 'search',
          builder: (context, state) => const SearchPage(),
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          builder: (context, state) => const SettingsPage(),
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(child: Text('Route not found: ${state.uri}')),
  ),
);
