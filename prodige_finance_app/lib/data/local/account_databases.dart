import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'app_database.dart';

/// Une base SQLite par compte : chaque compte connecté sur l'appareil a ses
/// propres entreprise, produits, factures… (avant, tous les comptes partageaient
/// la même base). La démo a sa base dédiée et ne touche jamais aux vraies données.
class AccountDatabases extends ChangeNotifier {
  AccountDatabases._({
    required this.directory,
    required String? encryptionKey,
    required AppDatabase Function(String path, String? key) opener,
    required String initialKey,
    required AppDatabase initial,
  })  : _encryptionKey = encryptionKey,
        _opener = opener,
        _currentKey = initialKey,
        _current = initial {
    _opened[initialKey] = initial;
  }

  /// Ouvre la base du compte [initialAccountKey] dans [directory].
  ///
  /// Migration : l'ancienne base unique (`prodige_finance.db`) devient celle du
  /// compte local existant, sans perte de données.
  factory AccountDatabases.open({
    required String directory,
    required String initialAccountKey,
    String? encryptionKey,
    AppDatabase Function(String path, String? key)? opener,
  }) {
    final open = opener ?? ((path, key) => AppDatabase.openFile(path, encryptionKey: key));
    final legacy = File(p.join(directory, legacyFileName));
    final target = File(p.join(directory, fileNameFor(initialAccountKey)));
    if (legacy.existsSync() && !target.existsSync()) {
      legacy.renameSync(target.path);
    }
    return AccountDatabases._(
      directory: directory,
      encryptionKey: encryptionKey,
      opener: open,
      initialKey: initialAccountKey,
      initial: open(target.path, encryptionKey),
    );
  }

  static const legacyFileName = 'prodige_finance.db';
  static const guestKey = 'local';
  static const demoKey = 'demo';

  final String directory;
  final String? _encryptionKey;
  final AppDatabase Function(String path, String? key) _opener;

  String _currentKey;
  AppDatabase _current;

  /// Bases déjà ouvertes, gardées ouvertes jusqu'à la fermeture de l'app : un écran
  /// encore affiché pendant la bascule peut finir sa lecture sans « database closed ».
  final Map<String, AppDatabase> _opened = {};

  AppDatabase get current => _current;
  String get currentKey => _currentKey;
  bool get isDemo => _currentKey == demoKey;

  /// Clé de base d'un compte : empreinte de l'e-mail (pas d'e-mail en clair dans le nom de fichier).
  static String keyForEmail(String? email) {
    final normalized = (email ?? '').trim().toLowerCase();
    if (normalized.isEmpty) return guestKey;
    return sha256.convert(utf8.encode('prodige-account:$normalized')).toString().substring(0, 20);
  }

  static String fileNameFor(String key) => 'prodige_finance_$key.db';

  /// Bascule sur la base de [accountKey] (créée vide au besoin).
  void switchTo(String accountKey) {
    if (accountKey == _currentKey) return;
    _current = _opened.putIfAbsent(
      accountKey,
      () => _opener(p.join(directory, fileNameFor(accountKey)), _encryptionKey),
    );
    _currentKey = accountKey;
    notifyListeners();
  }

  void switchToEmail(String? email) => switchTo(keyForEmail(email));

  @override
  void dispose() {
    for (final db in _opened.values) {
      db.close();
    }
    _opened.clear();
    super.dispose();
  }
}
