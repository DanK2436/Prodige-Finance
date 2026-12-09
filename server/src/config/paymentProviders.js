export const MERCHANT_DISPLAY_NAME = 'Prodige Finance';

export const CURRENCY_CONFIG = {
  CDF: { code: 'CDF', symbol: 'FC', decimals: 0, cdfPerUnit: 1, maishapayCode: 'CDF' },
  USD: { code: 'USD', symbol: '$', decimals: 2, cdfPerUnit: 2850, maishapayCode: 'USD' },
  EUR: { code: 'EUR', symbol: '€', decimals: 2, cdfPerUnit: 3080, maishapayCode: 'EUR' },
  XAF: { code: 'XAF', symbol: 'FCFA', decimals: 0, cdfPerUnit: 4.65, maishapayCode: 'CFA' },
  XOF: { code: 'XOF', symbol: 'FCFA', decimals: 0, cdfPerUnit: 4.65, maishapayCode: 'CFA' },
};

export const PAYMENT_COUNTRIES = [
  {
    code: 'CD',
    name: 'RD Congo (RDC)',
    dialCode: '+243',
    defaultCurrency: 'CDF',
    supportedCurrencies: ['CDF', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['AIRTEL', 'ORANGE', 'MPESA'],
  },
  {
    code: 'CG',
    name: 'Congo-Brazzaville',
    dialCode: '+242',
    defaultCurrency: 'XAF',
    supportedCurrencies: ['XAF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['AIRTEL', 'MTN'],
  },
  {
    code: 'CM',
    name: 'Cameroun',
    dialCode: '+237',
    defaultCurrency: 'XAF',
    supportedCurrencies: ['XAF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['ORANGE', 'MTN'],
  },
  {
    code: 'GA',
    name: 'Gabon',
    dialCode: '+241',
    defaultCurrency: 'XAF',
    supportedCurrencies: ['XAF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['AIRTEL'],
  },
  {
    code: 'CI',
    name: "Côte d'Ivoire",
    dialCode: '+225',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['ORANGE', 'MTN', 'MOOV', 'WAVE'],
  },
  {
    code: 'SN',
    name: 'Sénégal',
    dialCode: '+221',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['ORANGE', 'WAVE'],
  },
  {
    code: 'BF',
    name: 'Burkina Faso',
    dialCode: '+226',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['ORANGE', 'MOOV'],
  },
  {
    code: 'ML',
    name: 'Mali',
    dialCode: '+223',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['ORANGE', 'MOOV'],
  },
  {
    code: 'TG',
    name: 'Togo',
    dialCode: '+228',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['MOOV'],
  },
  {
    code: 'BJ',
    name: 'Bénin',
    dialCode: '+229',
    defaultCurrency: 'XOF',
    supportedCurrencies: ['XOF', 'EUR', 'USD'],
    mobileMoneySupported: true,
    mobileOperators: ['MTN', 'MOOV'],
  },
  {
    code: 'FR',
    name: 'France',
    dialCode: '+33',
    defaultCurrency: 'EUR',
    supportedCurrencies: ['EUR', 'USD'],
    mobileMoneySupported: false,
    mobileOperators: [],
  },
  {
    code: 'BE',
    name: 'Belgique',
    dialCode: '+32',
    defaultCurrency: 'EUR',
    supportedCurrencies: ['EUR', 'USD'],
    mobileMoneySupported: false,
    mobileOperators: [],
  },
  {
    code: 'CA',
    name: 'Canada',
    dialCode: '+1',
    defaultCurrency: 'USD',
    supportedCurrencies: ['USD', 'EUR'],
    mobileMoneySupported: false,
    mobileOperators: [],
  },
  {
    code: 'US',
    name: 'États-Unis',
    dialCode: '+1',
    defaultCurrency: 'USD',
    supportedCurrencies: ['USD'],
    mobileMoneySupported: false,
    mobileOperators: [],
  },
  {
    code: 'OTHER',
    name: 'Autre pays (Cartes internationales uniquement)',
    dialCode: '+',
    defaultCurrency: 'USD',
    supportedCurrencies: ['USD', 'EUR'],
    mobileMoneySupported: false,
    mobileOperators: [],
  },
];

export const PAYMENT_PROVIDERS = [
  {
    id: 'AIRTEL',
    name: 'Airtel Money',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'AIRTEL',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['CDF', 'USD', 'XAF'],
    prefixes: ['+24397', '+24398', '+24399', '+24390'],
    brandColor: '#E40000',
    logoPath: '/assets/payments/airtel_money.png',
    description: 'Paiement instantané par validation USSD au nom de Prodige Finance.',
  },
  {
    id: 'ORANGE',
    name: 'Orange Money',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'ORANGE',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['CDF', 'USD', 'XAF', 'XOF'],
    prefixes: ['+24384', '+24385', '+24389', '+24380'],
    brandColor: '#FF7900',
    logoPath: '/assets/payments/orange_money.png',
    description: 'Paiement instantané par validation USSD au nom de Prodige Finance.',
  },
  {
    id: 'MPESA',
    name: 'M-Pesa',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'MPESA',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['CDF', 'USD'],
    prefixes: ['+24381', '+24382', '+24383'],
    brandColor: '#009A44',
    logoPath: '/assets/payments/mpesa.png',
    description: 'Paiement instantané par validation USSD Vodacom au nom de Prodige Finance.',
  },
  {
    id: 'MTN',
    name: 'MTN MoMo',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'MTN',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['XAF', 'XOF'],
    prefixes: [],
    brandColor: '#FFCC00',
    logoPath: '/assets/payments/mtn_momo.png',
    description: 'Paiement Mobile Money via MTN MoMo.',
  },
  {
    id: 'MOOV',
    name: 'Moov Money',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'MOOV',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['XOF'],
    prefixes: [],
    brandColor: '#0055A4',
    logoPath: '/assets/payments/moov_money.png',
    description: 'Paiement Mobile Money via Moov Money.',
  },
  {
    id: 'WAVE',
    name: 'Wave',
    channel: 'MOBILEMONEY',
    maishapayChannel: 'MOBILEMONEY',
    maishapayProvider: 'WAVE',
    requiresPhone: true,
    ussdSupported: true,
    currencies: ['XOF'],
    prefixes: [],
    brandColor: '#1DC8FF',
    logoPath: '/assets/payments/wave.png',
    description: 'Paiement Mobile Money via Wave.',
  },
  {
    id: 'MASTERCARD',
    name: 'MasterCard',
    channel: 'CARD',
    maishapayChannel: 'CARD',
    maishapayProvider: 'MASTERCARD',
    requiresPhone: false,
    ussdSupported: false,
    currencies: ['USD', 'CDF', 'EUR', 'XAF', 'XOF'],
    prefixes: [],
    brandColor: '#EB001B',
    logoPath: '/assets/payments/mastercard.png',
    description: 'Paiement sécurisé par carte MasterCard (3D Secure MaishaPay).',
  },
  {
    id: 'VISA',
    name: 'Visa Card',
    channel: 'CARD',
    maishapayChannel: 'CARD',
    maishapayProvider: 'VISA',
    requiresPhone: false,
    ussdSupported: false,
    currencies: ['USD', 'CDF', 'EUR', 'XAF', 'XOF'],
    prefixes: [],
    brandColor: '#1A1F71',
    logoPath: '/assets/payments/visa.png',
    description: 'Paiement sécurisé par carte Visa (3D Secure MaishaPay).',
  },
];

export function getPaymentProvider(providerId) {
  const normalized = String(providerId || '').trim().toUpperCase();
  return PAYMENT_PROVIDERS.find((p) => p.id === normalized) || null;
}

export function getCountryConfig(countryCode) {
  const code = String(countryCode || 'CD').trim().toUpperCase();
  return PAYMENT_COUNTRIES.find((c) => c.code === code) || PAYMENT_COUNTRIES[0];
}

export function getCurrencyConfig(currencyCode) {
  const code = String(currencyCode || 'CDF').trim().toUpperCase();
  return CURRENCY_CONFIG[code] || CURRENCY_CONFIG.CDF;
}

/**
 * Convertit un montant stocké en base CDF vers la devise choisie.
 * Retourne `{ amountMajor, amountMinor, currency, displayLabel }`.
 */
export function convertPlanPriceFromCdf(priceCdf, targetCurrency = 'CDF') {
  const cfg = getCurrencyConfig(targetCurrency);
  const base = Number(priceCdf || 0);
  if (base <= 0) {
    return {
      amountMajor: 0,
      amountMinor: 0,
      currency: cfg.code,
      maishapayCurrency: cfg.maishapayCode,
    };
  }
  const rawMajor = base / cfg.cdfPerUnit;
  const amountMajor =
    cfg.decimals === 0 ? Math.max(100, Math.round(rawMajor)) : Number(Math.max(1, rawMajor).toFixed(2));
  const amountMinor = cfg.decimals === 0 ? amountMajor : Math.round(amountMajor * 100);
  return {
    amountMajor,
    amountMinor,
    currency: cfg.code,
    maishapayCurrency: cfg.maishapayCode,
  };
}

export function normalizePhoneForCountry(rawPhone, countryCode = 'CD') {
  const country = getCountryConfig(countryCode);
  const digits = String(rawPhone || '').replace(/[\s\-().]/g, '');
  if (!digits) return '';
  if (digits.startsWith('+')) return digits;
  if (digits.startsWith('00')) return `+${digits.slice(2)}`;
  const dialNoPlus = country.dialCode.replace('+', '');
  if (dialNoPlus && digits.startsWith(dialNoPlus)) return `+${digits}`;
  if (country.code === 'CD') {
    if (digits.startsWith('0') && digits.length === 10) return `+243${digits.slice(1)}`;
    if (digits.length === 9 && (digits.startsWith('8') || digits.startsWith('9'))) return `+243${digits}`;
  } else if (dialNoPlus && digits.startsWith('0') && digits.length >= 8) {
    return `+${dialNoPlus}${digits.slice(1)}`;
  } else if (dialNoPlus && digits.length >= 7) {
    return `+${dialNoPlus}${digits}`;
  }
  return digits;
}

export function normalizeRdcPhone(rawPhone) {
  return normalizePhoneForCountry(rawPhone, 'CD');
}

export function validateCountryAndProvider(countryCode, providerId, normalizedPhone) {
  const country = getCountryConfig(countryCode);
  const provider = getPaymentProvider(providerId);
  if (!provider) {
    return 'Agrégateur de paiement non supporté.';
  }

  if (provider.channel === 'CARD') {
    return null;
  }

  if (!country.mobileMoneySupported) {
    return `Le paiement Mobile Money n’est pas pris en charge pour ${country.name}. Utilisez une carte Visa ou MasterCard.`;
  }

  if (!country.mobileOperators.includes(provider.id)) {
    return `${provider.name} n’est pas disponible pour ${country.name}. Opérateurs acceptés : ${country.mobileOperators.join(', ')}.`;
  }

  if (country.code === 'CD' && normalizedPhone && normalizedPhone.startsWith('+243')) {
    const matchesSelected = provider.prefixes.some((p) => normalizedPhone.startsWith(p));
    if (!matchesSelected) {
      const detected = PAYMENT_PROVIDERS.find(
        (p) => p.requiresPhone && p.prefixes.some((prefix) => normalizedPhone.startsWith(prefix)),
      );
      if (detected) {
        return `Ce numéro (${normalizedPhone}) appartient à ${detected.name}. Sélectionnez ${detected.name} ou saisissez un numéro ${provider.name} (${provider.prefixes.join(', ')}).`;
      }
      return `Le numéro ${normalizedPhone} ne correspond pas aux préfixes ${provider.name} (${provider.prefixes.join(', ')}).`;
    }
  }

  return null;
}

export function validateMobileMoneyPrefix(providerId, normalizedPhone) {
  return validateCountryAndProvider('CD', providerId, normalizedPhone);
}
