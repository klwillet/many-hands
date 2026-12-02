import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'services/store.dart';
import 'widgets/ui.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/issues_screen.dart';
import 'screens/search_screen.dart';
import 'screens/people_screen.dart';
import 'screens/messages_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(ChangeNotifierProvider(create: (_) => AuthState(), child: const ManyHandsApp()));
}

ThemeData _theme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: C.accent, brightness: b, primary: b == Brightness.light ? C.accent : C.accentOnDark);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: b == Brightness.light ? Colors.white : const Color(0xFF000000),
    appBarTheme: const AppBarTheme(centerTitle: true, scrolledUnderElevation: 0.5),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
    ),
  );
}

class ManyHandsApp extends StatelessWidget {
  const ManyHandsApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Many Hands',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: const Gate(),
      // Follow the phone's light/dark setting. The app's own colors (C, Tone) read C.dark,
      // and the key rebuilds every screen if the setting changes while the app is open.
      builder: (context, child) {
        C.dark = Theme.of(context).brightness == Brightness.dark;
        return KeyedSubtree(key: ValueKey(C.dark), child: child!);
      },
    );
  }
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (!auth.userLoaded) return const _Loading();
    if (auth.user == null) return const AuthScreen();
    if (auth.banned == null) return const _Loading();
    if (auth.banned!) return const RemovedScreen();
    if (!auth.memberLoaded) return const _Loading();
    if (auth.member == null) return const FinishProfileScreen();
    // A fresh DataStore per signed-in user, so nothing leaks between accounts.
    final uid = auth.user!.uid;
    return MultiProvider(
      key: ValueKey(uid),
      providers: [
        ChangeNotifierProvider(create: (_) => DataStore()),
        ChangeNotifierProvider(create: (_) => UnreadStore(uid)),
      ],
      child: const Shell(),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: Logo(size: 64)));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int get tab => Tabs.current.value;
  set tab(int v) => Tabs.current.value = v;
  final _keys = List.generate(5, (_) => GlobalKey<NavigatorState>());

  @override
  void initState() {
    super.initState();
    Tabs.current.addListener(_onTab);
  }

  void _onTab() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Tabs.current.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    if (data.loading) return const _Loading();
    const pages = [HomeScreen(), IssuesScreen(), SearchScreen(), MessagesScreen(), PeopleScreen()];
    final unread = context.watch<UnreadStore>().total;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        final nav = _keys[tab].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (tab != 0) {
          tab = 0;
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: tab,
          children: [
            for (var i = 0; i < pages.length; i++)
              Navigator(
                key: _keys[i],
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => pages[i]),
              ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) {
            if (i == tab) _keys[i].currentState?.popUntil((r) => r.isFirst);
            tab = i;
          },
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Issues'),
            const NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: 'Search'),
            NavigationDestination(
              icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.chat_bubble_outline)),
              selectedIcon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.chat_bubble)),
              label: 'Messages',
            ),
            const NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'People'),
          ],
        ),
      ),
    );
  }
}
