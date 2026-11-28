/// App root: loads the services once (model, settings, correction log), then shows the app.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'core/model/grader.dart';
import 'data/correction_log.dart';
import 'data/settings_store.dart';
import 'l10n/app_localizations.dart';
import 'state/session.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/onboarding_screen.dart';

/// Everything screens need, loaded once at start and provided with `provider`.
class AppServices {
  final Grader grader;
  final SettingsStore settings;
  final CorrectionLog corrections;
  final Session session;

  AppServices(this.grader, this.settings, this.corrections) : session = Session(settings);

  static Future<AppServices> load() async {
    final grader = await Grader.load();
    final settings = await SettingsStore.load();
    final docs = await getApplicationDocumentsDirectory();
    return AppServices(grader, settings, CorrectionLog(Directory('${docs.path}/corrections')));
  }
}

const _locale = Locale('id');

ThemeData _theme() => ThemeData(colorSchemeSeed: const Color(0xFFC62828), useMaterial3: true);

MaterialApp _materialApp({required Widget home}) => MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: _theme(),
      locale: _locale,
      supportedLocales: const [_locale],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final Future<AppServices> _services = AppServices.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _services,
      builder: (context, snap) {
        if (snap.hasError) {
          return _materialApp(home: _Message(error: '${snap.error}'));
        }
        if (!snap.hasData) return _materialApp(home: const _Message());
        final services = snap.data!;
        return MultiProvider(
          providers: [
            Provider<AppServices>.value(value: services),
            ChangeNotifierProvider<SettingsStore>.value(value: services.settings),
            ChangeNotifierProvider<Session>.value(value: services.session),
          ],
          child: _materialApp(
            home: services.settings.onboardingSeen ? const HomeScreen() : const OnboardingScreen(firstRun: true),
          ),
        );
      },
    );
  }
}

/// Splash while loading, or the load error.
class _Message extends StatelessWidget {
  final String? error;
  const _Message({this.error});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error == null) const CircularProgressIndicator() else const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 16),
              Text(error == null ? l.loading : l.loadError(error!), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
