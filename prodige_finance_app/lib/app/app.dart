import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import 'providers.dart';
import 'router.dart';

class ProdigeFinanceApp extends ConsumerStatefulWidget {
  const ProdigeFinanceApp({super.key});

  @override
  ConsumerState<ProdigeFinanceApp> createState() => _ProdigeFinanceAppState();
}

class _ProdigeFinanceAppState extends ConsumerState<ProdigeFinanceApp>
    with WidgetsBindingObserver {
  Timer? _inactivityTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(sessionProvider).bootstrap());
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      final minutes = ref.read(sessionProvider).state.autoLockMinutes;
      if (minutes <= 1) {
        ref.read(sessionProvider).lock();
      }
    }
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    final session = ref.read(sessionProvider);
    if (session.state.stage != AuthStage.authenticated) return;
    final minutes = session.state.autoLockMinutes;
    _inactivityTimer = Timer(Duration(minutes: minutes), () {
      if (mounted) ref.read(sessionProvider).lock();
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Listener(
      onPointerDown: (_) => _resetInactivityTimer(),
      child: MaterialApp.router(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        routerConfig: router,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('fr', 'FR'),
          Locale('en', 'US'),
        ],
        locale: const Locale('fr', 'FR'),
      ),
    );
  }
}
