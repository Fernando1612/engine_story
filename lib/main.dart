import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'screens/home_screen.dart';
import 'screens/create_screen.dart';
import 'screens/read_screen.dart';
import 'screens/read_detail_screen.dart';
import 'providers/theme_provider.dart';
import 'screens/story_details_screen.dart';
import 'screens/explore_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/library_screen.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final _router = GoRouter(
      routes: [
        GoRoute(path: '/', name: 'home', builder: (context, state) => const HomeScreen()),
        GoRoute(path: '/create', name: 'create', builder: (context, state) => const StoryDetailsScreen()),
        GoRoute(
          path: '/details/:id',
          name: 'details',
          builder: (context, state) {
            final id = state.pathParameters['id'] ?? '';
            return StoryDetailsScreen(storyId: id);
          },
        ),
        GoRoute(path: '/edit/:id', name: 'edit', builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return CreateScreen(storyId: id);
        }),
        GoRoute(path: '/read', name: 'read', builder: (context, state) => const ReadScreen()),
        GoRoute(path: '/projects', name: 'projects', builder: (context, state) => const ProjectsScreen()),
        GoRoute(path: '/library', name: 'library', builder: (context, state) => const LibraryScreen()),
        GoRoute(
          path: '/read/:id',
          name: 'readDetail',
          builder: (context, state) {
            final id = state.pathParameters['id'] ?? '';
            return ReadDetailScreen(storyId: id);
          },
        ),
        GoRoute(path: '/explore', name: 'explore', builder: (context, state) => const ExploreScreen()),
      ],
    );

    final lightTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
      useMaterial3: true,
      textTheme: GoogleFonts.interTextTheme(),
    );

    final darkTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey, brightness: Brightness.dark),
      useMaterial3: true,
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
      brightness: Brightness.dark,
    );

    final themeMode = ref.watch(themeNotifierProvider);

    return MaterialApp.router(
      title: 'Engine Stories',
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
