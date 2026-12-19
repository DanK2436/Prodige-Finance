// Génère la paire de clés RSA des licences.
// - La clé privée va dans LICENSE_JWT_PRIVATE_KEY (serveur uniquement, jamais dans Git).
// - n et e vont dans les secrets GitHub LICENSE_PUBLIC_KEY_N / LICENSE_PUBLIC_KEY_E
//   (passés à l'app avec --dart-define, ils ne sont pas secrets).
// Usage : npm run license-keys   (écrit license_private_key.pem dans le dossier courant)
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const outFile = path.resolve(process.argv[2] || 'license_private_key.pem');
if (fs.existsSync(outFile)) {
  console.error(`${outFile} existe déjà : supprimez-le d'abord si vous voulez vraiment changer de clé.`);
  console.error('Attention : changer de clé invalide les licences hors ligne déjà émises.');
  process.exit(1);
}

const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
fs.writeFileSync(outFile, pem, { mode: 0o600 });
const jwk = publicKey.export({ format: 'jwk' });

console.log(`Clé privée écrite dans : ${outFile}`);
console.log('');
// Forme la plus courte (DER base64, ~1,6 Ko) : Netlify limite les variables d'une fonction à 4 Ko.
const der = privateKey.export({ type: 'pkcs8', format: 'der' }).toString('base64');
console.log('Serveur (.env ou variables Netlify) — une seule ligne :');
console.log(`LICENSE_JWT_PRIVATE_KEY=${der}`);
console.log('');
console.log('Secrets GitHub pour les builds de l\'app (publics, non sensibles) :');
console.log(`LICENSE_PUBLIC_KEY_N=${jwk.n}`);
console.log(`LICENSE_PUBLIC_KEY_E=${jwk.e}`);
