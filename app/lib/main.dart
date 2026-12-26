import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/map/map_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/theme_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: AranesTechApp()));
}

class AranesTechApp extends ConsumerWidget {
  const AranesTechApp({
    this.mapBuilder,
    this.routersBuilder,
    this.juanfiBuilder,
    this.clientsBuilder,
    super.key,
  });

  final WidgetBuilder? mapBuilder;
  final WidgetBuilder? routersBuilder;
  final WidgetBuilder? juanfiBuilder;
  final WidgetBuilder? clientsBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authControllerProvider);

    return MaterialApp(
      title: 'AranesTech',
      debugShowCheckedModeBanner: false,
      theme: buildAranesTechTheme(Brightness.light),
      darkTheme: buildAranesTechTheme(Brightness.dark),
      themeMode: themeMode,
      home: !auth.initialized
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (auth.isSignedIn
              ? AppShell(
                  mapBuilder: mapBuilder ?? (_) => const MapScreen(),
                  routersBuilder: routersBuilder,
                  juanfiBuilder: juanfiBuilder,
                  clientsBuilder: clientsBuilder,
                )
              : const LoginScreen()),
    );
  }
}
