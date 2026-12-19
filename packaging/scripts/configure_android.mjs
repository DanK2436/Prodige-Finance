import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '../..');

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const idx = a.indexOf('=');
    return idx === -1 ? [a, 'true'] : [a.slice(0, idx).replace(/^--/, ''), a.slice(idx + 1)];
  }),
);

const appDir = path.resolve(args.appDir || '.');
const variant = args.variant === 'admin' ? 'admin' : 'client';
const appLabel = args.label || (variant === 'admin' ? 'Prodige Finance Admin' : 'Prodige Finance');
const appId = args.appId || (variant === 'admin' ? 'com.prodigefinance.admin' : 'com.prodigefinance.app');

// 1. Copier les icônes mipmap-* générées
const iconSrcRoot = path.join(ROOT, 'packaging', 'icons', 'android', variant);
const resDestRoot = path.join(appDir, 'android', 'app', 'src', 'main', 'res');
for (const entry of fs.readdirSync(iconSrcRoot)) {
  const srcFile = path.join(iconSrcRoot, entry, 'ic_launcher.png');
  const dstDir = path.join(resDestRoot, entry);
  if (fs.existsSync(srcFile)) {
    fs.mkdirSync(dstDir, { recursive: true });
    fs.copyFileSync(srcFile, path.join(dstDir, 'ic_launcher.png'));
  }
}

// 2. Configurer AndroidManifest.xml (Nom d'app, permissions réseau, url_launcher)
const manifestPath = path.join(appDir, 'android', 'app', 'src', 'main', 'AndroidManifest.xml');
if (fs.existsSync(manifestPath)) {
  let xml = fs.readFileSync(manifestPath, 'utf8');
  xml = xml.replace(/android:label="[^"]*"/, `android:label="${appLabel}"`);

  if (!xml.includes('android.permission.INTERNET')) {
    xml = xml.replace(
      '<application',
      '    <uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n    <application',
    );
  }
  if (!xml.includes('android:usesCleartextTraffic')) {
    xml = xml.replace('<application', '<application\n        android:usesCleartextTraffic="true"');
  }
  if (!xml.includes('<intent>\n            <action android:name="android.intent.action.VIEW"')) {
    xml = xml.replace(
      '</queries>',
      '        <intent>\n            <action android:name="android.intent.action.VIEW" />\n            <data android:scheme="https" />\n        </intent>\n        <intent>\n            <action android:name="android.intent.action.VIEW" />\n            <data android:scheme="http" />\n        </intent>\n    </queries>',
    );
  }
  fs.writeFileSync(manifestPath, xml, 'utf8');
}

// 3. Configurer build.gradle / build.gradle.kts (minSdk >= 23, applicationId, release signing via key.properties si présent)
const gradleKts = path.join(appDir, 'android', 'app', 'build.gradle.kts');
const gradleGroovy = path.join(appDir, 'android', 'app', 'build.gradle');
const keyPropsPath = path.join(appDir, 'android', 'key.properties');
const hasKeystore = fs.existsSync(keyPropsPath);

if (fs.existsSync(gradleKts)) {
  let kts = fs.readFileSync(gradleKts, 'utf8');
  kts = kts.replace(/applicationId\s*=\s*"[^"]+"/, `applicationId = "${appId}"`);
  kts = kts.replace(/compileSdk\s*=\s*flutter\.compileSdkVersion/, 'compileSdk = 36');
  kts = kts.replace(/minSdk\s*=\s*flutter\.minSdkVersion/, 'minSdk = 23');
  kts = kts.replace(/minSdkVersion\s+flutter\.minSdkVersion/, 'minSdk = 23');

  if ((hasKeystore || process.env.ANDROID_KEYSTORE_PATH) && !kts.includes('create("release")')) {
    kts = kts.replace(
      'buildTypes {',
      `signingConfigs {\n        create("release") {\n            keyAlias = System.getenv("ANDROID_KEY_ALIAS") ?: "prodigefinance"\n            keyPassword = System.getenv("ANDROID_KEY_PASSWORD") ?: "ProdigeKey2026!"\n            storeFile = file(System.getenv("ANDROID_KEYSTORE_PATH") ?: "prodige-release.jks")\n            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD") ?: "ProdigeKey2026!"\n        }\n    }\n\n    buildTypes {`,
    );
    kts = kts.replace(
      'signingConfig = signingConfigs.getByName("debug")',
      'signingConfig = signingConfigs.getByName("release")',
    );
  }
  fs.writeFileSync(gradleKts, kts, 'utf8');
} else if (fs.existsSync(gradleGroovy)) {
  let gr = fs.readFileSync(gradleGroovy, 'utf8');
  gr = gr.replace(/applicationId\s+"[^"]+"/, `applicationId "${appId}"`);
  gr = gr.replace(/compileSdk\s+flutter\.compileSdkVersion/, 'compileSdk 36');
  gr = gr.replace(/minSdk\s+flutter\.minSdkVersion/, 'minSdk 23');
  gr = gr.replace(/minSdkVersion\s+flutter\.minSdkVersion/, 'minSdkVersion 23');

  if (hasKeystore && !gr.includes('key.properties')) {
    gr = `def keystoreProperties = new Properties()\ndef keystorePropertiesFile = rootProject.file('key.properties')\nif (keystorePropertiesFile.exists()) {\n    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n}\n\n` + gr;
    gr = gr.replace(
      'buildTypes {',
      `signingConfigs {\n        release {\n            keyAlias keystoreProperties['keyAlias']\n            keyPassword keystoreProperties['keyPassword']\n            storeFile file(keystoreProperties['storeFile'])\n            storePassword keystoreProperties['storePassword']\n        }\n    }\n    buildTypes {`,
    );
    gr = gr.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release');
  }
  fs.writeFileSync(gradleGroovy, gr, 'utf8');
}

// 4. Forcer compileSdk >= 36 sur tous les plugins Android.
//    Ex. : file_picker fixe compileSdk = 34 dans son propre build.gradle, alors que
//    flutter_plugin_android_lifecycle exige 36 (échec checkReleaseAarMetadata).
//    finalizeDsl (API officielle d'AGP) s'exécute APRÈS le build.gradle du plugin et
//    AVANT le verrouillage de sa configuration : c'est le seul moment fiable pour
//    écraser sa valeur (un simple configure, ou afterEvaluate, passe trop tôt ou trop tard).
const rootGradleKts = path.join(appDir, 'android', 'build.gradle.kts');
if (fs.existsSync(rootGradleKts)) {
  let rootKts = fs.readFileSync(rootGradleKts, 'utf8');
  // Marqueur unique : le script peut être relancé sans dupliquer le bloc.
  const marker = '// prodige:force-compileSdk-36-finalizeDsl';
  const block = [
    `    ${marker}`,
    '    plugins.withId("com.android.library") {',
    '        extensions.configure<com.android.build.api.variant.LibraryAndroidComponentsExtension> {',
    '            finalizeDsl { android ->',
    '                if ((android.compileSdk ?: 0) < 36) {',
    '                    android.compileSdk = 36',
    '                }',
    '            }',
    '        }',
    '    }',
  ].join('\n');
  if (!rootKts.includes(marker)) {
    // Retire les versions précédentes de ce patch, avec ou sans afterEvaluate.
    rootKts = rootKts
      .replace(/\n {4}\/\/ prodige:force-compileSdk-36\n {4}plugins\.withId\("com\.android\.library"\) \{\n {8}afterEvaluate \{\n[\s\S]*?\n {8}\}\n {4}\}/, '')
      .replace(/\n {4}plugins\.withId\("com\.android\.library"\) \{\n {8}afterEvaluate \{\n {12}extensions\.configure<com\.android\.build\.gradle\.LibraryExtension> \{\n[\s\S]*?\n {8}\}\n {4}\}/, '')
      .replace(/\n {4}plugins\.withId\("com\.android\.library"\) \{\n {8}extensions\.configure<com\.android\.build\.gradle\.LibraryExtension> \{\n {12}compileSdk = 36\n {8}\}\n {4}\}/, '');
    rootKts = rootKts.replace('subprojects {', `subprojects {\n${block}`);
    fs.writeFileSync(rootGradleKts, rootKts, 'utf8');
  }
}

console.log(`Android branding & Gradle configured for ${appLabel} (${appId}), keystore=${hasKeystore}`);
