import { env } from '../config/env.js';

export function escapeHtml(text) {
  return String(text || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function formatAmount(cents, currency = 'CDF') {
  const value = currency === 'CDF' ? Number(cents || 0) : Number(cents || 0) / 100;
  const formatted = new Intl.NumberFormat('fr-FR').format(value);
  const sym = currency === 'CDF' ? 'FC' : currency;
  return `${formatted} ${sym}`;
}

export class BrevoService {
  constructor({ sendTransport } = {}) {
    this.customTransport = Boolean(sendTransport);
    this.sendTransport = sendTransport || this._defaultSendTransport.bind(this);
  }

  /** Configuré si une clé Brevo existe, ou si un transport a été fourni (tests). */
  get isConfigured() {
    return env.hasBrevo || this.customTransport;
  }

  async _defaultSendTransport(payload) {
    if (!env.brevoApiKey) {
      return { delivered: false, simulated: true, reason: 'BREVO_API_KEY_MISSING' };
    }

    const res = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: {
        'api-key': env.brevoApiKey,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify(payload),
    });

    if (!res.ok) {
      const body = await res.text().catch(() => '');
      throw new Error(`Brevo API error ${res.status}: ${body}`);
    }
    const data = await res.json().catch(() => ({}));
    return { delivered: true, simulated: false, messageId: data.messageId || null };
  }

  async sendEmail({ toEmail, toName, subject, htmlContent, textContent, replyTo }) {
    if (!toEmail) {
      return { delivered: false, skipped: true, reason: 'NO_RECIPIENT' };
    }
    const payload = {
      sender: {
        name: env.brevoSenderName,
        email: env.brevoSenderEmail,
      },
      to: [{ email: toEmail, name: toName || toEmail }],
      subject,
      htmlContent,
      textContent,
      ...(replyTo?.email ? { replyTo } : {}),
    };
    return this.sendTransport(payload);
  }

  async sendPaymentConfirmationEmail({
    toEmail,
    toName,
    reference,
    planName,
    amountCents,
    currency,
    expiresAt,
  }) {
    const amountText = formatAmount(amountCents, currency);
    const expDate = expiresAt ? new Date(expiresAt).toLocaleDateString('fr-FR') : '—';
    const subject = `Confirmation de paiement Prodige Finance (${reference})`;
    const htmlContent = `
      <div style="font-family:Inter,Arial,sans-serif;background:#F2F5F1;padding:24px;color:#001C10">
        <div style="max-width:560px;margin:0 auto;background:#FFFFFF;border:1px solid #DCE5DD;border-radius:16px;overflow:hidden">
          <div style="background:#002C18;color:#FFFFFF;padding:20px 24px">
            <strong style="font-size:18px;letter-spacing:0.6px">PRODIGE <span style="color:#5CB84C">FINANCE</span></strong>
          </div>
          <div style="padding:24px">
            <h2 style="margin:0 0 12px;color:#046820">Paiement confirmé et abonnement activé</h2>
            <p>Bonjour ${escapeHtml(toName || 'Client')},</p>
            <p>Nous confirmons la réception de votre paiement MaishaPay et l'activation de votre licence <strong>Prodige Finance</strong>.</p>
            <table style="width:100%;border-collapse:collapse;margin:16px 0;background:#F2F5F1;border-radius:12px">
              <tr><td style="padding:10px 14px;color:#475A4F">Référence</td><td style="padding:10px 14px;font-weight:700">${escapeHtml(reference)}</td></tr>
              <tr><td style="padding:10px 14px;color:#475A4F">Abonnement</td><td style="padding:10px 14px;font-weight:700">${escapeHtml(planName)}</td></tr>
              <tr><td style="padding:10px 14px;color:#475A4F">Montant payé</td><td style="padding:10px 14px;font-weight:700">${escapeHtml(amountText)}</td></tr>
              <tr><td style="padding:10px 14px;color:#475A4F">Valable jusqu'au</td><td style="padding:10px 14px;font-weight:700">${escapeHtml(expDate)}</td></tr>
            </table>
            <p style="color:#475A4F;font-size:13px">Votre application synchronisera automatiquement votre licence lors de la prochaine connexion.</p>
          </div>
          <div style="background:#002C18;color:rgba(255,255,255,0.88);padding:14px 24px;font-style:italic;font-size:13px">
            Votre partenaire pour une gestion financière intelligente
          </div>
        </div>
      </div>
    `;
    const textContent = `Paiement confirmé (${reference}) — Plan ${planName}, Montant ${amountText}, Valable jusqu'au ${expDate}.`;
    return this.sendEmail({ toEmail, toName, subject, htmlContent, textContent });
  }

  async sendAdminOtpEmail({ toEmail, code, expiresMinutes = 10, purpose = 'Connexion console administration' }) {
    const subject = `Code OTP Prodige Finance : ${code}`;
    const htmlContent = `
      <div style="font-family:Inter,Arial,sans-serif;background:#F2F5F1;padding:24px;color:#001C10">
        <div style="max-width:480px;margin:0 auto;background:#FFFFFF;border:1px solid #DCE5DD;border-radius:16px;padding:24px">
          <strong style="color:#046820;font-size:16px">PRODIGE FINANCE — Sécurité Admin</strong>
          <h2 style="margin:14px 0 8px">${escapeHtml(purpose)}</h2>
          <p style="color:#475A4F">Utilisez le code OTP à usage unique ci-dessous (valable ${expiresMinutes} minutes) :</p>
          <div style="margin:18px 0;padding:16px;text-align:center;background:#D0E8CC;color:#002C18;border-radius:12px;font-size:28px;font-weight:800;letter-spacing:6px">
            ${escapeHtml(code)}
          </div>
          <p style="color:#475A4F;font-size:12px">Si vous n'êtes pas à l'origine de cette demande, ignorez cet e-mail et vérifiez le journal d'audit.</p>
        </div>
      </div>
    `;
    const textContent = `Votre code OTP Prodige Finance (${purpose}) : ${code}. Valable ${expiresMinutes} minutes.`;
    return this.sendEmail({ toEmail, toName: 'Administrateur', subject, htmlContent, textContent });
  }
}
