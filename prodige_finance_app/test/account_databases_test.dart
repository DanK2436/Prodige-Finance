import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodige_finance_app/data/local/account_databases.dart';
import 'package:prodige_finance_app/data/local/app_database.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('pf_accounts_'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('chaque compte a sa propre base, la démo aussi', () {
    final dbs = AccountDatabases.open(
      directory: dir.path,
      initialAccountKey: AccountDatabases.keyForEmail('alice@exemple.cd'),
    );
    dbs.current.setSetting('company_hint', 'Boutique Alice');

    dbs.switchToEmail('bob@exemple.cd');
    expect(dbs.current.getSetting('company_hint'), isNull, reason: 'Bob ne voit pas les données d\'Alice');
    dbs.current.setSetting('company_hint', 'Dépôt Bob');

    dbs.switchTo(AccountDatabases.demoKey);
    expect(dbs.isDemo, isTrue);
    expect(dbs.current.getSetting('company_hint'), isNull);

    dbs.switchToEmail('ALICE@exemple.cd ');
    expect(dbs.current.getSetting('company_hint'), 'Boutique Alice');
    dbs.dispose();
  });

  test('l\'ancienne base unique est reprise par le compte existant', () {
    final legacyPath = p.join(dir.path, AccountDatabases.legacyFileName);
    final legacy = AppDatabase.openFile(legacyPath);
    legacy.setSetting('company_hint', 'Données historiques');
    legacy.close();

    final dbs = AccountDatabases.open(
      directory: dir.path,
      initialAccountKey: AccountDatabases.keyForEmail('alice@exemple.cd'),
    );
    expect(dbs.current.getSetting('company_hint'), 'Données historiques');
    expect(File(legacyPath).existsSync(), isFalse);
    dbs.dispose();
  });

  test('la clé de base ne contient pas l\'e-mail en clair', () {
    final key = AccountDatabases.keyForEmail('alice@exemple.cd');
    expect(key, isNot(contains('alice')));
    expect(AccountDatabases.keyForEmail(''), AccountDatabases.guestKey);
  });
}
