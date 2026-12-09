import 'package:intl/intl.dart';

/// Format des montants : « 2 500 000 FC » (séparateur de milliers = espace insécable fine).
class Money {
  Money._();

  static const _symbols = {'CDF': 'FC', 'USD': r'$', 'EUR': '€', 'XAF': 'FCFA', 'XOF': 'FCFA'};
  static const _decimals = {'CDF': 0, 'USD': 2, 'EUR': 2, 'XAF': 0, 'XOF': 0};

  static String symbol(String currency) => _symbols[currency] ?? currency;

  /// [value] est exprimé en unité principale (ex. 2500000 pour 2 500 000 FC).
  static String number(num value, String currency) {
    final dec = _decimals[currency] ?? 2;
    final f = NumberFormat.decimalPatternDigits(locale: 'fr_FR', decimalDigits: dec);
    return f.format(value).replaceAll('\u00A0', '\u202F');
  }

  static String format(num value, String currency) =>
      '${number(value, currency)}\u00A0${symbol(currency)}';
}
