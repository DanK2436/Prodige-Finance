import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/app.dart';
import 'app/providers.dart';
import 'core/config/app_config.dart';
import 'core/security/secure_storage_service.dart';
import 'data/local/account_databases.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppConfig.hasSupabase) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  }

  final storage = SecureStorageService(FlutterSecureKeyValueStore());
  final dbKey = await storage.getOrCreateDbKey();
  final docsDir = await getApplicationDocumentsDirectory();
  final dbFolder = Directory(p.join(docsDir.path, 'ProdigeFinance'));
  if (!await dbFolder.exists()) {
    await dbFolder.create(recursive: true);
  }
  // Une base par compte : on rouvre celle du dernier compte connecté sur l'appareil.
  final account = await storage.getLocalAccount();
  final databases = AccountDatabases.open(
    directory: dbFolder.path,
    initialAccountKey: AccountDatabases.keyForEmail(account.email),
    encryptionKey: dbKey,
  );

  runApp(
    ProviderScope(
      overrides: [
        accountDatabasesProvider.overrideWith((ref) => databases),
        secureStorageProvider.overrideWithValue(storage),
      ],
      child: const ProdigeFinanceApp(),
    ),
  );
}
