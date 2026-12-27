'use strict';

// Optional mail transport for B59, disabled until owner verifies email,
// sender domain and provider credentials in server-only environment variables.
// Only sends to the preconfigured address. No credentials in logs.
function createOwnerRecoverySender({env = process.env, fetchImpl = fetch} = {}) {
  if (env.GOALVDLINE_OWNER_RECOVERY_ENABLED !== 'true' ||
      typeof env.GOALVDLINE_OWNER_RECOVERY_EMAIL !== 'string' ||
      typeof env.GOALVDLINE_OWNER_RECOVERY_EMAIL_FROM !== 'string' ||
      typeof env.GOALVDLINE_OWNER_RECOVERY_RESEND_KEY !== 'string' ||
      !env.GOALVDLINE_OWNER_RECOVERY_RESEND_KEY.startsWith('re_')) {
    return null;
  }
  const from = env.GOALVDLINE_OWNER_RECOVERY_EMAIL_FROM;
  const to = env.GOALVDLINE_OWNER_RECOVERY_EMAIL;
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(from) ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to)) return null;

  return async ({to: recipient, code, expiresInMinutes, purpose = 'recovery'}) => {
    const notice = purpose === 'password-changed';
    const valid = notice ? code === undefined && expiresInMinutes === undefined :
      /^\d{8}$/.test(code) && expiresInMinutes === 10 &&
      ['activation', 'recovery', 'password-reset'].includes(purpose);
    if (recipient !== to || !valid) {
      throw new Error('Invalid owner recovery dispatch');
    }
    const subject = {
      activation:'GoalVdLine: verifica la prima attivazione',
      recovery:'GoalVdLine: codice di recupero accesso',
      'password-reset':'GoalVdLine · Reimposta la password',
      'password-changed':'GoalVdLine · Password modificata',
    }[purpose];
    const text = notice
      ? 'La password dell’area proprietario è stata modificata. Le sessioni precedenti sono state chiuse. Se non riconosci questa modifica, contatta subito chi gestisce il servizio.'
      : purpose === 'password-reset'
        ? 'Usa questo codice solo nella pagina di GoalVdLine in cui hai iniziato a cambiare la password. ' +
          'Codice monouso ' + code + '\nScade tra 10 minuti. Non condividerlo. ' +
          'Se non hai richiesto il codice, ignora questa email.'
        : (purpose === 'activation'
          ? 'Hai richiesto la prima attivazione proprietario GoalVdLine. '
          : 'Hai richiesto un accesso di emergenza a GoalVdLine. ') +
          'Il codice monouso è: ' + code + '\n' +
          'Scade tra 10 minuti. Se non hai richiesto questo codice, ' +
          'ignora questa email.';
    const response = await fetchImpl('https://api.resend.com/emails', {
      method: 'POST',
      redirect: 'error',
      headers: {
        Authorization: 'Bearer ' + env.GOALVDLINE_OWNER_RECOVERY_RESEND_KEY,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        from, to: [recipient], subject, text,
      }),
      signal: AbortSignal.timeout(7000),
    });
    if (response.status !== 200 && response.status !== 201) {
      // Log only the status, never response body, recipient, OTP or API key.
      console.warn('GoalVdLine owner mail provider HTTP status:', response.status);
      throw new Error('Owner recovery provider unavailable');
    }
  };
}

module.exports = {createOwnerRecoverySender};
