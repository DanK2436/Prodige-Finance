// Base de l'API (voir js/config.js) : vide = même origine que le site.
const PF_API_BASE = String((window.PF_CONFIG && window.PF_CONFIG.apiBase) || '').replace(/\/+$/, '');
const apiUrl = (path) => PF_API_BASE + path;
const PF_API_ORIGIN = (() => {
  try {
    return PF_API_BASE ? new URL(PF_API_BASE).origin : window.location.origin;
  } catch {
    return window.location.origin;
  }
})();

// Mobile navigation drawer
const mobileMenuBtn = document.getElementById('mobileMenuBtn');
const mobileNavDrawer = document.getElementById('mobileNavDrawer');
if (mobileMenuBtn && mobileNavDrawer) {
  // État lisible par les lecteurs d'écran, fermeture au clavier (Échap).
  mobileMenuBtn.setAttribute('aria-controls', 'mobileNavDrawer');
  mobileMenuBtn.setAttribute('aria-expanded', 'false');
  const setOpen = (open) => {
    mobileNavDrawer.classList.toggle('open', open);
    mobileMenuBtn.setAttribute('aria-expanded', String(open));
  };
  mobileMenuBtn.addEventListener('click', () => setOpen(!mobileNavDrawer.classList.contains('open')));
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && mobileNavDrawer.classList.contains('open')) {
      setOpen(false);
      mobileMenuBtn.focus();
    }
  });
}

// Scroll reveal animations (accessible + performant)
const revealTargets = document.querySelectorAll('.card, .stat-card, .price-card, .split-block, .table-wrap, .cta-banner, .payments-banner');
revealTargets.forEach((el, idx) => {
  el.classList.add('reveal');
  el.style.transitionDelay = `${Math.min((idx % 4) * 70, 210)}ms`;
});

if ('IntersectionObserver' in window) {
  const obs = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        if (entry.isIntersecting) {
          entry.target.classList.add('is-visible');
          obs.unobserve(entry.target);
        }
      }
    },
    { threshold: 0.12 },
  );
  revealTargets.forEach((el) => obs.observe(el));
} else {
  revealTargets.forEach((el) => el.classList.add('is-visible'));
}

// Contact form handler (contact.html)
const contactForm = document.getElementById('contactForm');
const contactStatus = document.getElementById('contactStatus');
if (contactForm && contactStatus) {
  contactForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    const payload = {
      name: document.getElementById('contactName').value,
      email: document.getElementById('contactEmail').value,
      phone: document.getElementById('contactPhone').value,
      subject: document.getElementById('contactSubject').value,
      message: document.getElementById('contactMessage').value,
    };
    contactStatus.textContent = 'Envoi en cours...';
    try {
      const res = await fetch(apiUrl('/api/contact'), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(data.error || 'Envoi impossible pour le moment.');
      if (data.delivered === false) {
        throw new Error('Votre message n\'a pas pu être transmis.');
      }
      contactStatus.textContent = 'Merci ! Votre message a bien été transmis. Vous allez recevoir un e-mail de confirmation.';
      contactForm.reset();
    } catch (err) {
      contactStatus.textContent = `${err.message} Réessayez dans quelques minutes ou utilisez les coordonnées de cette page.`;
    }
  });
}

// Downloads manifest loader (telechargements.html)
const downloadsGrid = document.getElementById('downloadsGrid');
if (downloadsGrid) {
  (async () => {
    try {
      const res = await fetch(apiUrl('/api/releases'));
      let manifest = res.ok ? await res.json() : null;
      // API indisponible ou sans liste de fichiers (ex. fonction Netlify) : manifest statique du site.
      if (!manifest || !manifest.artifacts || Object.keys(manifest.artifacts).length === 0) {
        manifest = await (await fetch('downloads/manifest.json')).json();
      }
      const meta = document.getElementById('releaseMeta');
      if (meta) {
        meta.textContent = `Version ${manifest.version} · Dernière publication : ${new Date(manifest.generatedAt).toLocaleString('fr-FR')}`;
      }

      const items = [
        {
          key: 'clientWindows',
          badge: 'Logiciel Desktop',
          previewMode: 'desktop-client',
          desc: 'Poste de caisse, facturation PDF A4/80mm, inventaire complet et base chiffrée sur Windows 10/11.',
          req: 'Windows 10 / 11 (64-bit) · 4 Go RAM · 150 Mo disque',
        },
        {
          key: 'clientAndroid',
          badge: 'Application Mobile',
          previewMode: 'mobile-client',
          desc: 'Ventes rapides, scan de codes-barres, suivi des dépenses et tableau de bord hors-ligne sur Android.',
          req: 'Android 8.0+ · ARM64 / ARMv7 · 60 Mo stockage',
        },
      ];

      function buildDeviceMockup(mode) {
        const box = document.createElement('div');
        box.className = 'dl-preview';
        const isMobile = mode.startsWith('mobile');

        const frame = document.createElement('div');
        frame.style.width = isMobile ? '46px' : '74px';
        frame.style.height = isMobile ? '62px' : '50px';
        frame.style.borderRadius = isMobile ? '10px' : '8px';
        frame.style.background = '#042C24';
        frame.style.padding = '5px';
        frame.style.display = 'flex';
        frame.style.flexDirection = 'column';
        frame.style.justifyContent = 'space-between';
        frame.style.flexShrink = '0';

        const bar = document.createElement('div');
        bar.style.height = '6px';
        bar.style.borderRadius = '99px';
        bar.style.background = '#08852E';

        const mid = document.createElement('div');
        mid.style.height = isMobile ? '28px' : '22px';
        mid.style.borderRadius = '4px';
        mid.style.background = '#F2F5F1';

        frame.append(bar, mid);

        const metaEl = document.createElement('div');
        const line1 = document.createElement('strong');
        line1.style.display = 'block';
        line1.style.fontSize = '13px';
        line1.textContent = 'Prodige Finance (Offline-first)';
        const line2 = document.createElement('span');
        line2.className = 'muted';
        line2.style.fontSize = '12px';
        line2.textContent = isMobile ? 'Package APK natif Android' : 'Exécutable natif Windows 64-bit';
        metaEl.append(line1, line2);

        box.append(frame, metaEl);
        return box;
      }

      downloadsGrid.innerHTML = '';
      for (const item of items) {
        const art = manifest.artifacts?.[item.key];
        const card = document.createElement('article');
        card.className = 'card reveal is-visible';

        const badge = document.createElement('span');
        badge.className = 'pill-badge';
        badge.textContent = item.badge;

        const title = document.createElement('h3');
        title.style.marginTop = '14px';
        title.textContent = art?.label || item.badge;

        const preview = buildDeviceMockup(item.previewMode);

        const p = document.createElement('p');
        p.className = 'muted';
        p.textContent = item.desc;

        const req = document.createElement('p');
        req.className = 'muted';
        req.style.fontSize = '13px';
        const sizeMb = art?.sizeBytes ? `${(art.sizeBytes / (1024 * 1024)).toFixed(1)} Mo` : 'Publication automatique après compilation';
        req.textContent = `${item.req} · ${sizeMb}`;

        const hashEl = document.createElement('p');
        hashEl.className = 'muted';
        hashEl.style.fontSize = '12px';
        hashEl.style.wordBreak = 'break-all';
        hashEl.textContent = art?.sha256 ? `SHA-256 : ${art.sha256}` : 'Empreinte SHA-256 vérifiée lors de la publication.';

        const btn = document.createElement('a');
        btn.className = art?.available ? 'btn btn-primary' : 'btn btn-outline';
        btn.textContent = art?.available ? `Télécharger (${art.fileName})` : 'Disponible après publication de la version';
        const resolvedUrl = art?.downloadUrl
          ? String(art.downloadUrl).replace(/^\/downloads\//, 'downloads/')
          : '#pipeline-ci';
        btn.href = art?.available ? resolvedUrl : '#pipeline-ci';

        card.append(badge, title, preview, p, req, hashEl, btn);
        downloadsGrid.appendChild(card);
      }
    } catch {
      // Fallback silencieux
    }
  })();
}

// Tarifs / Subscription checkout modal (tarifs.html) — pays/devises, loader 4 min, retour carte sur la page
const checkoutModal = document.getElementById('checkoutModal');
if (checkoutModal) {
  let selectedPlanId = 'annual';
  let selectedPlanName = 'Abonnement Annuel';
  let selectedProvider = 'MPESA';
  let selectedCountry = 'CD';
  let selectedCurrency = 'CDF';
  let activeReference = null;
  let pollTimer = null;
  let countdownTimer = null;
  let expiresAtMs = 0;
  const PAYMENT_TIMEOUT_MS = 4 * 60 * 1000;

  let plansCatalog = {
    trial_14d: { id: 'trial_14d', name: 'Essai gratuit 14 jours', price_cents: 0, duration_days: 14 },
    monthly: { id: 'monthly', name: 'Mensuel', price_cents: 35000, duration_days: 30 },
    annual: { id: 'annual', name: 'Abonnement Annuel', price_cents: 350000, duration_days: 365 },
    full_software: { id: 'full_software', name: 'Logiciel Complet', price_cents: 950000, duration_days: 36500 },
  };

  let currenciesCatalog = {
    CDF: { code: 'CDF', symbol: 'FC', decimals: 0, cdfPerUnit: 1 },
    USD: { code: 'USD', symbol: '$', decimals: 2, cdfPerUnit: 2850 },
    EUR: { code: 'EUR', symbol: '€', decimals: 2, cdfPerUnit: 3080 },
    XAF: { code: 'XAF', symbol: 'FCFA', decimals: 0, cdfPerUnit: 4.65 },
    XOF: { code: 'XOF', symbol: 'FCFA', decimals: 0, cdfPerUnit: 4.65 },
  };

  let countriesCatalog = [
    {
      code: 'CD',
      name: 'RD Congo (RDC)',
      dialCode: '+243',
      defaultCurrency: 'CDF',
      supportedCurrencies: ['CDF', 'USD'],
      mobileMoneySupported: true,
      mobileOperators: ['AIRTEL', 'ORANGE', 'MPESA'],
    },
  ];

  const PROVIDER_LOGOS = {
    AIRTEL: {
      src: 'assets/payments/airtel_money.png',
      label: 'Airtel Money',
      prefixes: ['+24397', '+24398', '+24399', '+24390'],
      hint: '+243 97 / 98 / 99 / 90',
      placeholder: '+243 979 022 998',
    },
    ORANGE: {
      src: 'assets/payments/orange_money.png',
      label: 'Orange Money',
      prefixes: ['+24384', '+24385', '+24389', '+24380'],
      hint: '+243 84 / 85 / 89 / 80',
      placeholder: '+243 852 793 324',
    },
    MPESA: {
      src: 'assets/payments/mpesa.png',
      label: 'M-Pesa',
      prefixes: ['+24381', '+24382', '+24383'],
      hint: '+243 81 / 82 / 83',
      placeholder: '+243 812 345 678',
    },
    MTN: { src: '', label: 'MTN MoMo', prefixes: [], hint: 'Numéro local', placeholder: '+237 670 000 000' },
    MOOV: { src: '', label: 'Moov Money', prefixes: [], hint: 'Numéro local', placeholder: '+225 010 000 0000' },
    WAVE: { src: '', label: 'Wave', prefixes: [], hint: 'Numéro local', placeholder: '+221 770 000 000' },
    MASTERCARD: { src: 'assets/payments/mastercard.png', label: 'MasterCard' },
    VISA: { src: 'assets/payments/visa.png', label: 'Visa Card' },
  };

  const pageCountrySelect = document.getElementById('pageCountrySelect');
  const pageCurrencySelect = document.getElementById('pageCurrencySelect');
  const countryChannelNotice = document.getElementById('countryChannelNotice');
  const modalCountrySelect = document.getElementById('modalCountrySelect');
  const modalCurrencySelect = document.getElementById('modalCurrencySelect');
  const modalCountryRestriction = document.getElementById('modalCountryRestriction');

  const checkoutForm = document.getElementById('checkoutForm');
  const processingView = document.getElementById('paymentProcessingView');
  const planTitle = document.getElementById('modalPlanTitle');
  const phoneWrap = document.getElementById('modalPhoneWrap');
  const phonePrefixHint = document.getElementById('modalPhonePrefixHint');
  const phoneInput = document.getElementById('modalPhone');
  const cardFieldsWrap = document.getElementById('modalCardFieldsWrap');
  const firstNameInput = document.getElementById('modalFirstName');
  const lastNameInput = document.getElementById('modalLastName');
  const cardPhoneInput = document.getElementById('modalCardPhone');
  const cityInput = document.getElementById('modalCity');
  const addressInput = document.getElementById('modalAddress');
  const emailInput = document.getElementById('modalEmail');
  const ussdNotice = document.getElementById('modalUssdNotice');
  const checkoutStatus = document.getElementById('modalStatus');
  const submitBtn = document.getElementById('modalSubmitBtn');

  const payProcLogo = document.getElementById('payProcLogo');
  const payProcPlan = document.getElementById('payProcPlan');
  const paySpinner = document.getElementById('paySpinner');
  const paySuccessIcon = document.getElementById('paySuccessIcon');
  const payErrorIcon = document.getElementById('payErrorIcon');
  const payExpiredIcon = document.getElementById('payExpiredIcon');
  const payTimerWrap = document.getElementById('payTimerWrap');
  const payCountdown = document.getElementById('payCountdown');
  const payProgressTrack = document.getElementById('payProgressTrack');
  const payProgressFill = document.getElementById('payProgressFill');
  const payProcTitle = document.getElementById('payProcTitle');
  const payProcDesc = document.getElementById('payProcDesc');
  const payMetaRef = document.getElementById('payMetaRef');
  const payMetaTarget = document.getElementById('payMetaTarget');
  const payMetaState = document.getElementById('payMetaState');
  const cardActionWrap = document.getElementById('modalCardActionWrap');
  const cardSecureLinkBtn = document.getElementById('cardSecureLinkBtn');
  const payRetryBtn = document.getElementById('payRetryBtn');
  const payDownloadBtn = document.getElementById('payDownloadBtn');
  const payCloseDoneBtn = document.getElementById('payCloseDoneBtn');

  function getCountryObj(code) {
    return countriesCatalog.find((c) => c.code === code) || countriesCatalog[0];
  }

  function convertPrice(priceCdf, currencyCode) {
    const cfg = currenciesCatalog[currencyCode] || currenciesCatalog.CDF;
    const base = Number(priceCdf || 0);
    if (base <= 0) return { amount: 0, formatted: `0 ${cfg.symbol}` };
    const raw = base / cfg.cdfPerUnit;
    const val = cfg.decimals === 0 ? Math.max(100, Math.round(raw)) : Number(Math.max(1, raw).toFixed(2));
    const numStr = val.toLocaleString('fr-FR', {
      minimumFractionDigits: cfg.decimals,
      maximumFractionDigits: cfg.decimals,
    });
    return { amount: val, formatted: `${numStr} ${cfg.symbol}` };
  }

  function renderPlanPrices() {
    document.querySelectorAll('[data-plan-price]').forEach((el) => {
      const id = el.dataset.planPrice;
      const plan = plansCatalog[id];
      if (!plan) return;
      const converted = convertPrice(plan.price_cents, selectedCurrency);
      const suffix =
        id === 'trial_14d'
          ? '/ 14 jours'
          : id === 'monthly'
            ? '/ 30 jours'
            : id === 'annual'
              ? '/ 365 jours'
              : '/ licence à vie';
      el.innerHTML = `${converted.formatted} <span>${suffix}</span>`;
    });

    const activePlan = plansCatalog[selectedPlanId];
    if (activePlan && planTitle && !checkoutModal.classList.contains('hidden')) {
      const conv = convertPrice(activePlan.price_cents, selectedCurrency);
      planTitle.textContent = `Souscrire : ${activePlan.name} (${conv.formatted})`;
    }
  }

  function populateCurrencySelect(sel, country) {
    if (!sel) return;
    sel.innerHTML = '';
    const allowed = country.supportedCurrencies || [country.defaultCurrency];
    if (!allowed.includes(selectedCurrency)) {
      selectedCurrency = country.defaultCurrency;
    }
    for (const code of allowed) {
      const cfg = currenciesCatalog[code] || { code, symbol: code };
      const opt = document.createElement('option');
      opt.value = code;
      opt.textContent = `${code} (${cfg.symbol})`;
      if (code === selectedCurrency) opt.selected = true;
      sel.appendChild(opt);
    }
  }

  function syncCountryAndCurrencyUI() {
    const country = getCountryObj(selectedCountry);
    if (pageCountrySelect) pageCountrySelect.value = country.code;
    if (modalCountrySelect) modalCountrySelect.value = country.code;

    populateCurrencySelect(pageCurrencySelect, country);
    populateCurrencySelect(modalCurrencySelect, country);
    renderPlanPrices();

    if (countryChannelNotice) {
      countryChannelNotice.textContent = country.mobileMoneySupported
        ? `${country.name} : Mobile Money (${country.mobileOperators.join(', ')}) et Cartes Visa / MasterCard disponibles.`
        : `${country.name} : Mobile Money non pris en charge — paiement par carte Visa ou MasterCard uniquement.`;
    }

    if (modalCountryRestriction) {
      modalCountryRestriction.classList.toggle('hidden', country.mobileMoneySupported);
    }

    const chips = Array.from(document.querySelectorAll('[data-provider]'));
    for (const chip of chips) {
      const id = chip.dataset.provider;
      const isCard = id === 'MASTERCARD' || id === 'VISA';
      if (isCard) {
        chip.classList.remove('hidden', 'is-disabled');
      } else if (country.mobileMoneySupported && country.mobileOperators.includes(id)) {
        chip.classList.remove('hidden', 'is-disabled');
      } else if (country.code === 'CD' && ['AIRTEL', 'ORANGE', 'MPESA'].includes(id)) {
        chip.classList.remove('hidden', 'is-disabled');
      } else if (['MTN', 'MOOV', 'WAVE'].includes(id)) {
        chip.classList.add('hidden');
      } else {
        chip.classList.remove('hidden');
        chip.classList.add('is-disabled');
      }
    }

    const activeChip = chips.find((c) => c.dataset.provider === selectedProvider);
    if (!activeChip || activeChip.classList.contains('hidden') || activeChip.classList.contains('is-disabled')) {
      const fallback = country.mobileMoneySupported
        ? country.mobileOperators[0]
        : 'VISA';
      chips.forEach((c) => c.classList.toggle('selected', c.dataset.provider === fallback));
      applyProviderUI(fallback);
    } else {
      applyProviderUI(selectedProvider);
    }
  }

  function normalizeClientPhone(raw) {
    const country = getCountryObj(selectedCountry);
    const dialNoPlus = (country.dialCode || '+243').replace('+', '');
    const digits = String(raw || '').replace(/[\s\-().]/g, '');
    if (!digits) return '';
    if (digits.startsWith('+')) return digits;
    if (digits.startsWith('00')) return `+${digits.slice(2)}`;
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

  function stopTimers() {
    if (pollTimer) {
      clearInterval(pollTimer);
      pollTimer = null;
    }
    if (countdownTimer) {
      clearInterval(countdownTimer);
      countdownTimer = null;
    }
  }

  function showFormStep() {
    stopTimers();
    activeReference = null;
    if (checkoutForm) checkoutForm.classList.remove('hidden');
    if (processingView) processingView.classList.add('hidden');
    if (cardActionWrap) cardActionWrap.classList.add('hidden');
    if (cardSecureLinkBtn) cardSecureLinkBtn.href = '#';
    if (submitBtn) submitBtn.disabled = false;
  }

  function setLoaderVisualState(state) {
    paySpinner.classList.toggle('hidden', state !== 'pending');
    paySuccessIcon.classList.toggle('hidden', state !== 'paid');
    payErrorIcon.classList.toggle('hidden', state !== 'failed');
    payExpiredIcon.classList.toggle('hidden', state !== 'expired');

    const isPending = state === 'pending';
    payTimerWrap.classList.toggle('hidden', !isPending);
    payProgressTrack.classList.toggle('hidden', !isPending);

    payRetryBtn.classList.toggle('hidden', state !== 'failed' && state !== 'expired');
    payDownloadBtn.classList.toggle('hidden', state !== 'paid');
    payCloseDoneBtn.classList.toggle('hidden', state === 'pending');
  }

  function formatCountdown(msRemaining) {
    const totalSec = Math.max(0, Math.ceil(msRemaining / 1000));
    const min = String(Math.floor(totalSec / 60)).padStart(2, '0');
    const sec = String(totalSec % 60).padStart(2, '0');
    return `${min}:${sec}`;
  }

  function startCountdown() {
    stopTimers();
    expiresAtMs = Date.now() + PAYMENT_TIMEOUT_MS;
    payCountdown.textContent = '04:00';
    payProgressFill.style.width = '100%';

    countdownTimer = setInterval(() => {
      const remaining = expiresAtMs - Date.now();
      if (remaining <= 0) {
        stopTimers();
        setLoaderVisualState('expired');
        payCountdown.textContent = '00:00';
        payProgressFill.style.width = '0%';
        payProcTitle.textContent = 'Délai de paiement expiré (4 minutes)';
        payProcDesc.textContent = 'La transaction n’a pas été confirmée dans le délai imparti. Aucun paiement n’a été validé.';
        payMetaState.textContent = 'Expiré (04:00)';
        if (cardActionWrap) cardActionWrap.classList.add('hidden');
        return;
      }
      payCountdown.textContent = formatCountdown(remaining);
      const pct = Math.max(0, Math.min(100, (remaining / PAYMENT_TIMEOUT_MS) * 100));
      payProgressFill.style.width = `${pct.toFixed(1)}%`;
    }, 500);
  }

  async function pollPaymentStatus() {
    if (!activeReference) return;
    try {
      const res = await fetch(apiUrl(`/api/payments/public-status/${encodeURIComponent(activeReference)}`));
      if (!res.ok) return;
      const st = await res.json();
      if (st.status === 'paid') {
        stopTimers();
        setLoaderVisualState('paid');
        payProcTitle.textContent = 'Paiement réussi !';
        payProcDesc.textContent = 'Votre licence Prodige Finance est activée et votre reçu officiel vient d’être envoyé par e-mail.';
        payMetaState.textContent = 'Confirmé';
        if (cardActionWrap) cardActionWrap.classList.add('hidden');
      } else if (st.status === 'failed') {
        stopTimers();
        setLoaderVisualState('failed');
        payProcTitle.textContent = 'Paiement échoué ou refusé';
        payProcDesc.textContent = st.failureReason || 'La transaction n’a pas abouti. Vérifiez votre solde ou réessayez.';
        payMetaState.textContent = 'Échoué';
        if (cardActionWrap) cardActionWrap.classList.add('hidden');
      }
    } catch {
      // Poursuit la vérification jusqu'à confirmation ou expiration des 4 minutes
    }
  }

  function applyProviderUI(providerId) {
    selectedProvider = providerId;
    const isCard = providerId === 'MASTERCARD' || providerId === 'VISA';
    const country = getCountryObj(selectedCountry);
    phoneWrap.classList.toggle('hidden', isCard);
    if (cardFieldsWrap) cardFieldsWrap.classList.toggle('hidden', !isCard);

    if (isCard) {
      if (cardPhoneInput && !cardPhoneInput.value) {
        cardPhoneInput.placeholder = `${country.dialCode} ...`;
      }
      ussdNotice.textContent =
        'Renseignez vos informations de facturation. Vous serez dirigé vers le formulaire carte (N°, expiration, CVV) puis ramené automatiquement sur cette page avec le statut du paiement.';
    } else {
      const meta = PROVIDER_LOGOS[providerId];
      const hint = country.code === 'CD' && meta?.hint ? meta.hint : `Indicatif ${country.dialCode}`;
      const ph = country.code === 'CD' && meta?.placeholder ? meta.placeholder : `${country.dialCode} ...`;
      if (phonePrefixHint) phonePrefixHint.textContent = hint;
      if (phoneInput) phoneInput.placeholder = ph;
      ussdNotice.textContent =
        `Une demande USSD ${meta ? meta.label : ''} sera envoyée sur ce numéro (${hint}) pour valider le paiement.`;
    }
    checkoutStatus.textContent = '';
  }

  // Chargement dynamique des pays, devises et tarifs du catalogue
  (async () => {
    try {
      const [cfgRes, plansRes] = await Promise.all([
        fetch(apiUrl('/api/payments/config')),
        fetch(apiUrl('/api/license/plans')),
      ]);
      if (cfgRes.ok) {
        const cfg = await cfgRes.json();
        if (Array.isArray(cfg.countries) && cfg.countries.length) countriesCatalog = cfg.countries;
        if (cfg.currencies) currenciesCatalog = cfg.currencies;
      }
      if (plansRes.ok) {
        const pl = await plansRes.json();
        if (Array.isArray(pl.plans)) {
          for (const p of pl.plans) plansCatalog[p.id] = p;
        }
      }
      for (const sel of [pageCountrySelect, modalCountrySelect]) {
        if (!sel) continue;
        sel.innerHTML = '';
        for (const c of countriesCatalog) {
          const opt = document.createElement('option');
          opt.value = c.code;
          opt.textContent = `${c.name} (${c.defaultCurrency})`;
          if (c.code === selectedCountry) opt.selected = true;
          sel.appendChild(opt);
        }
      }
      syncCountryAndCurrencyUI();
    } catch {
      renderPlanPrices();
    }
  })();

  for (const sel of [pageCountrySelect, modalCountrySelect]) {
    if (!sel) continue;
    sel.addEventListener('change', () => {
      selectedCountry = sel.value;
      const c = getCountryObj(selectedCountry);
      selectedCurrency = c.defaultCurrency;
      syncCountryAndCurrencyUI();
    });
  }

  for (const sel of [pageCurrencySelect, modalCurrencySelect]) {
    if (!sel) continue;
    sel.addEventListener('change', () => {
      selectedCurrency = sel.value;
      if (pageCurrencySelect) pageCurrencySelect.value = selectedCurrency;
      if (modalCurrencySelect) modalCurrencySelect.value = selectedCurrency;
      renderPlanPrices();
    });
  }

  document.querySelectorAll('[data-buy-plan]').forEach((btn) => {
    btn.addEventListener('click', (e) => {
      e.preventDefault();
      selectedPlanId = btn.dataset.buyPlan;
      const planObj = plansCatalog[selectedPlanId];
      selectedPlanName = planObj ? planObj.name : btn.dataset.planLabel;
      const conv = convertPrice(planObj?.price_cents ?? 0, selectedCurrency);
      planTitle.textContent = `Souscrire : ${selectedPlanName} (${conv.formatted})`;
      checkoutStatus.textContent = '';
      showFormStep();
      syncCountryAndCurrencyUI();
      checkoutModal.classList.remove('hidden');
    });
  });

  document.getElementById('closeModalBtn').addEventListener('click', () => {
    stopTimers();
    checkoutModal.classList.add('hidden');
  });

  if (payRetryBtn) {
    payRetryBtn.addEventListener('click', () => {
      checkoutStatus.textContent = '';
      showFormStep();
    });
  }

  if (payCloseDoneBtn) {
    payCloseDoneBtn.addEventListener('click', () => {
      stopTimers();
      checkoutModal.classList.add('hidden');
    });
  }

  document.querySelectorAll('[data-provider]').forEach((chip) => {
    chip.addEventListener('click', () => {
      if (chip.classList.contains('is-disabled')) return;
      document.querySelectorAll('[data-provider]').forEach((c) => c.classList.remove('selected'));
      chip.classList.add('selected');
      applyProviderUI(chip.dataset.provider);
    });
  });

  window.addEventListener('message', (event) => {
    if (event.origin !== window.location.origin && event.origin !== PF_API_ORIGIN) return;
    if (event.data && event.data.type === 'PF_CARD_RETURN' && event.data.reference) {
      activeReference = event.data.reference;
      pollPaymentStatus();
    }
  });

  // Retour automatique sur la même page après paiement carte (?paymentRef=...)
  const urlParams = new URLSearchParams(window.location.search);
  const returnedRef = urlParams.get('paymentRef');
  if (returnedRef) {
    activeReference = returnedRef;
    planTitle.textContent = 'Statut du paiement par carte';
    checkoutForm.classList.add('hidden');
    processingView.classList.remove('hidden');
    payProcLogo.src = 'assets/payments/visa.png';
    payProcLogo.alt = 'Carte bancaire';
    payProcPlan.textContent = 'Vérification du paiement';
    payMetaRef.textContent = returnedRef;
    payMetaTarget.textContent = 'Carte bancaire';
    payMetaState.textContent = 'Vérification en cours';
    setLoaderVisualState('pending');
    startCountdown();
    checkoutModal.classList.remove('hidden');
    pollPaymentStatus();
    pollTimer = setInterval(pollPaymentStatus, 2500);
  }

  checkoutForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    const isCard = selectedProvider === 'MASTERCARD' || selectedProvider === 'VISA';
    const meta = PROVIDER_LOGOS[selectedProvider] || PROVIDER_LOGOS.MPESA;
    const country = getCountryObj(selectedCountry);

    if (!isCard) {
      if (!country.mobileMoneySupported) {
        checkoutStatus.textContent = `Le paiement Mobile Money n’est pas supporté pour ${country.name}. Utilisez Visa ou MasterCard.`;
        return;
      }
      const norm = normalizeClientPhone(phoneInput.value);
      if (!norm || norm.length < 9) {
        checkoutStatus.textContent = `Saisissez un numéro ${meta.label} valide (${country.dialCode}...).`;
        return;
      }
      if (country.code === 'CD' && norm.startsWith('+243') && meta.prefixes && !meta.prefixes.some((p) => norm.startsWith(p))) {
        const other = ['AIRTEL', 'ORANGE', 'MPESA'].find(
          (id) => PROVIDER_LOGOS[id].prefixes.some((p) => norm.startsWith(p)),
        );
        checkoutStatus.textContent = other
          ? `Ce numéro (${norm}) appartient à ${PROVIDER_LOGOS[other].label}. Sélectionnez ${PROVIDER_LOGOS[other].label} ou saisissez un numéro ${meta.label} (${meta.hint}).`
          : `Ce numéro ne correspond pas aux préfixes ${meta.label} (${meta.hint}).`;
        return;
      }
    } else {
      if (!firstNameInput.value.trim() || !lastNameInput.value.trim() || !addressInput.value.trim() || !cityInput.value.trim()) {
        checkoutStatus.textContent = 'Complétez prénom, nom, adresse et ville pour le paiement par carte.';
        return;
      }
      if (normalizeClientPhone(cardPhoneInput.value).length < 9) {
        checkoutStatus.textContent = 'Saisissez un numéro de téléphone valide pour la vérification 3D Secure.';
        return;
      }
    }

    // Passe immédiatement à l'écran de chargement 4 minutes (aucun blocage apparent)
    payProcLogo.src = meta.src || 'assets/payments/mpesa.png';
    payProcLogo.alt = meta.label;
    payProcPlan.textContent = `${selectedPlanName} (${selectedCurrency})`;
    payMetaRef.textContent = 'Génération...';
    payMetaTarget.textContent = isCard
      ? `${meta.label} (${firstNameInput.value.trim()} ${lastNameInput.value.trim()})`
      : `${meta.label} (${normalizeClientPhone(phoneInput.value)})`;
    payMetaState.textContent = 'Initialisation...';
    payProcTitle.textContent = isCard ? 'Préparation du formulaire carte...' : `Envoi de la demande USSD ${meta.label}...`;
    payProcDesc.textContent = isCard
      ? 'Connexion au portail sécurisé 3D Secure en cours...'
      : 'Transmission de la demande à votre opérateur mobile. Patientez quelques instants...';

    checkoutForm.classList.add('hidden');
    processingView.classList.remove('hidden');
    setLoaderVisualState('pending');
    startCountdown();

    try {
      const payload = isCard
        ? {
            planId: selectedPlanId,
            provider: selectedProvider,
            countryCode: selectedCountry,
            currency: selectedCurrency,
            returnPath: window.location.pathname || '/tarifs.html',
            firstName: firstNameInput.value.trim(),
            lastName: lastNameInput.value.trim(),
            phone: cardPhoneInput.value.trim(),
            address: addressInput.value.trim(),
            city: cityInput.value.trim(),
            email: emailInput.value.trim(),
          }
        : {
            planId: selectedPlanId,
            provider: selectedProvider,
            countryCode: selectedCountry,
            currency: selectedCurrency,
            phone: phoneInput.value.trim(),
            email: emailInput.value.trim(),
          };

      const res = await fetch(apiUrl('/api/payments/public-checkout'), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || 'Erreur lors du lancement du paiement');

      activeReference = data.reference;
      payMetaRef.textContent = data.reference;
      payMetaState.textContent = 'En attente de validation';

      if (data.ussdTriggered) {
        payProcTitle.textContent = 'Validation USSD en attente...';
        payProcDesc.textContent = `Confirmez la demande reçue sur ${data.phone || phoneInput.value.trim()} avec votre code PIN. Détection automatique en cours.`;
        if (cardActionWrap) cardActionWrap.classList.add('hidden');
      } else {
        payProcTitle.textContent = 'Saisie sécurisée de votre carte...';
        payProcDesc.textContent = 'Complétez les champs de votre carte (N°, expiration, CVV). Une fois terminé, vous serez ramené automatiquement sur cette page avec le statut.';
        if (data.checkoutUrl && data.checkoutUrl.startsWith('https://marchand.maishapay.online')) {
          if (cardSecureLinkBtn) {
            cardSecureLinkBtn.href = data.checkoutUrl;
            cardSecureLinkBtn.target = '_self';
          }
          if (cardActionWrap) cardActionWrap.classList.remove('hidden');
          const popup = window.open(data.checkoutUrl, 'maishapayCardCheckout', 'width=560,height=740');
          if (popup) {
            if (cardSecureLinkBtn) cardSecureLinkBtn.target = 'maishapayCardCheckout';
          } else {
            window.location.href = data.checkoutUrl;
          }
        }
      }

      pollTimer = setInterval(pollPaymentStatus, 2500);
    } catch (err) {
      stopTimers();
      setLoaderVisualState('failed');
      payProcTitle.textContent = 'Paiement refusé ou impossible';
      payProcDesc.textContent = err.message;
      payMetaState.textContent = 'Échoué';
      if (cardActionWrap) cardActionWrap.classList.add('hidden');
    }
  });
}
