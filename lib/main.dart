import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'src/design.dart';
import 'src/flashcard_store.dart';
import 'src/home_page.dart';
import 'src/model_store.dart';
import 'src/practice.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  runApp(const SceneSpeakApp());
}

class SceneSpeakApp extends StatefulWidget {
  const SceneSpeakApp({super.key});

  @override
  State<SceneSpeakApp> createState() => _SceneSpeakAppState();
}

class _SceneSpeakAppState extends State<SceneSpeakApp> {
  final _store = ModelStore();
  final _flashcards = FlashcardStore();
  late final _tutor = LocalTutor(_store);

  @override
  void initState() {
    super.initState();
    unawaited(_store.check().then((_) => _tutor.prepareForPhoto()));
    unawaited(_flashcards.load());
  }

  @override
  void dispose() {
    unawaited(_tutor.dispose());
    _store.dispose();
    _flashcards.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '随拍外语',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: appTheme(),
    home: HomePage(store: _store, tutor: _tutor, flashcards: _flashcards),
  );
}
