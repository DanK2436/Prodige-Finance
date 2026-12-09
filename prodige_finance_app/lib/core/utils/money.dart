import 'package:intl/intl.dart';

/// Format des montants : « 2 500 000 FC » (séparateur de milliers = espace insécable fine).
/// Les montants en base sont stockés en entiers (plus petite unité) pour éviter les erreurs d'arrondi.
class Money {
  Money._();

  static const _symbols = {
    'CDF': 'FC',
    'USD': r'$',
    'EUR': '€',
    'XAF': 'FCFA',
    'XOF': 'FCFA',
  };

  static const _decimals = {
    'CDF': 0,
    'USD': 2,
    'EUR': 2,
    'XAF': 0,
    'XOF': 0,
  };

  static const supportedCurrencies = ['CDF', 'USD', 'EUR', 'XAF', 'XOF'];

  static String symbol(String currency) => _symbols[currency] ?? currency;

  static int decimals(String currency) => _decimals[currency] ?? 2;

  static double fromMinor(int minor, String currency) {
    final dec = decimals(currency);
    if (dec == 0) return minor.toDouble();
    final factor = dec == 2 ? 100.0 : _pow10(dec).toDouble();
    return minor / factor;
  }

  static int toMinor(num major, String currency) {
    final dec = decimals(currency);
    if (dec == 0) return major.round();
    final factor = dec == 2 ? 100 : _pow10(dec);
    return (major * factor).round();
  }

  static int _pow10(int exp) {
    var result = 1;
    for (var i = 0; i < exp; i++) {
      result *= 10;
    }
    return result;
  }

  /// [value] est exprimé en unité principale (ex. 2500000 pour 2 500 000 FC).
  static String number(num value, String currency) {
    final dec = decimals(currency);
    final f = NumberFormat.decimalPatternDigits(locale: 'fr_FR', decimalDigits: dec);
    return f.format(value).replaceAll('\u00A0', '\u202F');
  }

  static String format(num value, String currency) =>
      '${number(value, currency)}\u00A0${symbol(currency)}';

  static String formatMinor(int minor, String currency) =>
      format(fromMinor(minor, currency), currency);

  static String numberMinor(int minor, String currency) =>
      number(fromMinor(minor, currency), currency);

  static String compact(num value, String currency) {
    final abs = value.abs();
    final sign = value < 0 ? '−' : '';
    final sym = symbol(currency);
    if (abs >= 1000000000) {
      return '$sign${(abs / 1000000000).toStringAsFixed(1).replaceAll('.', ',')}\u00A0Md\u00A0$sym';
    }
    if (abs >= 1000000) {
      return '$sign${(abs / 1000000).toStringAsFixed(1).replaceAll('.', ',')}\u00A0M\u00A0$sym';
    }
    if (abs >= 10000) {
      return '$sign${(abs / 1000).toStringAsFixed(0)}\u00A0k\u00A0$sym';
    }
    return format(value, currency);
  }
}
