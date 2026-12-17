import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { pathToFileURL } from 'node:url';

/**
 * Loads the real .ets core modules into a temporary .ts mirror directory so
 * Node.js 24 native TypeScript type-stripping executes our exact ArkTS source code.
 */
const projectRoot = path.resolve(import.meta.dirname, '..');
const etsRoot = path.join(projectRoot, 'entry', 'src', 'main', 'ets');
const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'harmony-mfa-test-'));

const filesToMirror = [
  'model/MfaModels.ets',
  'core/Base32.ets',
  'core/HashHmac.ets',
  'core/OtpEngine.ets',
  'core/OtpAuthUri.ets',
  'core/BackupSerializer.ets',
  'core/BrandIconCatalog.ets'
];

for (const relPath of filesToMirror) {
  const srcPath = path.join(etsRoot, relPath);
  const dstPath = path.join(tmpDir, relPath.replace(/\.ets$/, '.ts'));
  fs.mkdirSync(path.dirname(dstPath), { recursive: true });
  let content = fs.readFileSync(srcPath, 'utf8');
  // Rewrite relative extensionless imports to .ts for Node ESM resolution
  content = content.replace(/from\s+['"](\.[^'"]+)['"]/g, (_m, p1) => {
    return `from '${p1}.ts'`;
  });
  // Node native type-stripping requires `import type` for interfaces/type aliases
  content = content.replace(/import\s*\{([^}]+)\}\s*from\s*'\.\.\/model\/MfaModels\.ts';/g, 'import type {$1} from \'../model/MfaModels.ts\';');
  fs.writeFileSync(dstPath, content, 'utf8');
}

const Base32 = await import(pathToFileURL(path.join(tmpDir, 'core/Base32.ts')).href);
const OtpEngine = await import(pathToFileURL(path.join(tmpDir, 'core/OtpEngine.ts')).href);
const OtpAuthUri = await import(pathToFileURL(path.join(tmpDir, 'core/OtpAuthUri.ts')).href);
const BackupSerializer = await import(pathToFileURL(path.join(tmpDir, 'core/BackupSerializer.ts')).href);
const BrandIconCatalog = await import(pathToFileURL(path.join(tmpDir, 'core/BrandIconCatalog.ts')).href);

let passed = 0;
function test(name, fn) {
  fn();
  passed++;
  console.log(`  [PASS] ${name}`);
}

console.log('Running HarmonyOS MFA core RFC test suite...\n');

// 1. RFC 4648 Base32 tests
test('Base32 RFC 4648 decode/encode vectors', () => {
  const dec = (s) => Buffer.from(Base32.decodeBase32(s)).toString('utf8');
  assert.equal(dec('MY======'), 'f');
  assert.equal(dec('MZXQ===='), 'fo');
  assert.equal(dec('MZXW6==='), 'foo');
  assert.equal(dec('MZXW6YQ='), 'foob');
  assert.equal(dec('MZXW6YTB'), 'fooba');
  assert.equal(dec('MZXW6YTBOI======'), 'foobar');
  assert.equal(dec('mzxw-6ytb oi'), 'foobar');

  assert.equal(Base32.encodeBase32(Buffer.from('foobar', 'utf8'), true), 'MZXW6YTBOI======');
  assert.equal(Base32.isValidBase32('JBSW Y3DP EHPK 3PXP'), true);
  assert.equal(Base32.isValidBase32('INVALID0189!'), false);

  // Flexible auto-detection: Base32, Hex, Base64, raw text
  const pB32 = Base32.parseFlexibleSecret('jbsw-y3dp ehpk 3pxp');
  assert.equal(pB32.format, 'base32');
  assert.equal(pB32.base32Secret, 'JBSWY3DPEHPK3PXP');

  const pHex = Base32.parseFlexibleSecret('3132333435363738393031323334353637383930');
  assert.equal(pHex.format, 'hex');
  assert.equal(Buffer.from(Base32.decodeBase32(pHex.base32Secret)).toString('ascii'), '12345678901234567890');

  const pB64 = Base32.parseFlexibleSecret('MTIzNDU2Nzg5MDEyMzQ1Njc4OTA=');
  assert.equal(pB64.format, 'base64');
  assert.equal(Buffer.from(Base32.decodeBase32(pB64.base32Secret)).toString('ascii'), '12345678901234567890');

  // Encrypted AES-ECB secret (synthetic 48-byte ciphertext fixture) must be detected & rejected
  const encSecret = 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyAhIiMkJSYnKCkqKywtLi8w';
  assert.equal(Base32.isLikelyEncryptedSecret(encSecret), true);
  assert.equal(Base32.parseFlexibleSecret(encSecret), null);

  const pText = Base32.parseFlexibleSecret('my-custom-secret!@#');
  assert.equal(pText.format, 'text');
  assert.equal(Buffer.from(Base32.decodeBase32(pText.base32Secret)).toString('utf8'), 'my-custom-secret!@#');
});

// 2. RFC 4226 HOTP official 10 vectors
test('HOTP RFC 4226 official test vectors (counter 0..9)', () => {
  const key = Buffer.from('12345678901234567890', 'ascii');
  const expected = [
    '755224', '287082', '359152', '969429', '338314',
    '254676', '287922', '162583', '399871', '520489'
  ];
  for (let c = 0; c < expected.length; c++) {
    const code = OtpEngine.generateHotpFromKey(key, c, 6, 'SHA1');
    assert.equal(code, expected[c], `HOTP counter ${c} mismatch`);
  }
});

// 3. RFC 6238 TOTP official test vectors (SHA1, SHA256, SHA512, 8 digits)
test('TOTP RFC 6238 official test vectors (SHA1 / SHA256 / SHA512)', () => {
  const keySha1 = Buffer.from('12345678901234567890', 'ascii');
  const keySha256 = Buffer.from('12345678901234567890123456789012', 'ascii');
  const keySha512 = Buffer.from('1234567890123456789012345678901234567890123456789012345678901234', 'ascii');

  const vectors = [
    { timeSec: 59, sha1: '94287082', sha256: '46119246', sha512: '90693936' },
    { timeSec: 1111111109, sha1: '07081804', sha256: '68084774', sha512: '25091201' },
    { timeSec: 1111111111, sha1: '14050471', sha256: '67062674', sha512: '99943326' },
    { timeSec: 1234567890, sha1: '89005924', sha256: '91819424', sha512: '93441116' },
    { timeSec: 2000000000, sha1: '69279037', sha256: '90698825', sha512: '38618901' },
    { timeSec: 20000000000, sha1: '65353130', sha256: '77737706', sha512: '47863826' }
  ];

  for (const v of vectors) {
    const ms = v.timeSec * 1000;
    assert.equal(OtpEngine.generateTotpFromKey(keySha1, ms, 30, 8, 'SHA1'), v.sha1, `SHA1 @ ${v.timeSec}`);
    assert.equal(OtpEngine.generateTotpFromKey(keySha256, ms, 30, 8, 'SHA256'), v.sha256, `SHA256 @ ${v.timeSec}`);
    assert.equal(OtpEngine.generateTotpFromKey(keySha512, ms, 30, 8, 'SHA512'), v.sha512, `SHA512 @ ${v.timeSec}`);
  }
});

// 4. Snapshot formatting and remaining time calculation
test('TOTP snapshot formatting and remaining seconds', () => {
  const secretB32 = Base32.encodeBase32(Buffer.from('12345678901234567890', 'ascii'));
  const acc = {
    id: 'acc_1',
    issuer: 'GitHub',
    accountName: 'dev@example.com',
    secret: secretB32,
    type: 'totp',
    algorithm: 'SHA1',
    digits: 6,
    period: 30,
    counter: 0,
    note: '',
    createdAt: 0,
    updatedAt: 0
  };
  const snap = OtpEngine.generateOtpSnapshot(acc, 59_000);
  assert.equal(snap.code, '287082');
  assert.equal(snap.formattedCode, '287 082');
  assert.equal(snap.remainingSeconds, 1);
  assert.equal(snap.expiresAtMs, 60_000);
  assert.ok(snap.expiresAtText.startsWith('有效至 '));
});

// 5. otpauth:// URI parser & builder
test('otpauth:// URI parsing and round-trip serialization', () => {
  const uri = 'otpauth://totp/OpenAI:alice%40example.com?secret=JBSWY3DPEHPK3PXP&issuer=OpenAI&algorithm=SHA256&digits=8&period=60';
  const parsed = OtpAuthUri.parseOtpAuthUri(uri);
  assert.equal(parsed.type, 'totp');
  assert.equal(parsed.issuer, 'OpenAI');
  assert.equal(parsed.accountName, 'alice@example.com');
  assert.equal(parsed.secret, 'JBSWY3DPEHPK3PXP');
  assert.equal(parsed.algorithm, 'SHA256');
  assert.equal(parsed.digits, 8);
  assert.equal(parsed.period, 60);

  const rebuilt = OtpAuthUri.buildOtpAuthUri({
    ...parsed,
    id: 'test',
    note: '',
    createdAt: 0,
    updatedAt: 0
  });
  const reparsed = OtpAuthUri.parseOtpAuthUri(rebuilt);
  assert.equal(reparsed.issuer, 'OpenAI');
  assert.equal(reparsed.accountName, 'alice@example.com');
  assert.equal(reparsed.secret, 'JBSWY3DPEHPK3PXP');
  assert.equal(reparsed.algorithm, 'SHA256');
  assert.equal(reparsed.digits, 8);
  assert.equal(reparsed.period, 60);

  assert.throws(() => OtpAuthUri.parseOtpAuthUri('https://example.com'), /otpauth:\/\//);
  assert.throws(() => OtpAuthUri.parseOtpAuthUri('otpauth://totp/Test?secret='), /密钥/);
  const b64Uri = OtpAuthUri.parseOtpAuthUri('otpauth://totp/Test:u?secret=MTIzNDU2Nzg5MDEyMzQ1Njc4OTA=');
  assert.equal(Buffer.from(Base32.decodeBase32(b64Uri.secret)).toString('ascii'), '12345678901234567890');
  assert.throws(
    () => OtpAuthUri.parseOtpAuthUri('otpauth://totp/Test:u?secret=AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyAhIiMkJSYnKCkqKywtLi8w'),
    /加密/
  );
});

// 6. BackupSerializer round-trips and format detection
test('BackupSerializer Plain JSON, URI list, and encrypted format detection', () => {
  const sampleAccounts = [
    {
      id: 'id_1',
      issuer: 'GitHub',
      accountName: 'octocat',
      secret: 'JBSWY3DPEHPK3PXP',
      type: 'totp',
      algorithm: 'SHA1',
      digits: 6,
      period: 30,
      counter: 0,
      note: 'work',
      createdAt: 1,
      updatedAt: 1
    },
    {
      id: 'id_2',
      issuer: 'CorpVPN',
      accountName: 'alice',
      secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
      type: 'hotp',
      algorithm: 'SHA256',
      digits: 8,
      period: 30,
      counter: 42,
      note: '',
      createdAt: 2,
      updatedAt: 2
    }
  ];

  const plainJson = BackupSerializer.serializePlainJsonBackup(sampleAccounts);
  assert.equal(BackupSerializer.detectBackupFormat(plainJson), 'mfa-plain-json');
  const parsedPlain = BackupSerializer.parsePlainJsonBackup(plainJson);
  assert.equal(parsedPlain.length, 2);
  assert.equal(parsedPlain[0].issuer, 'GitHub');
  assert.equal(parsedPlain[1].type, 'hotp');
  assert.equal(parsedPlain[1].counter, 42);

  const uriList = BackupSerializer.serializeOtpAuthUriList(sampleAccounts);
  assert.equal(BackupSerializer.detectBackupFormat(uriList), 'otpauth-uri-list');
  const parsedUris = BackupSerializer.parseOtpAuthUriList(uriList);
  assert.equal(parsedUris.length, 2);
  assert.equal(parsedUris[0].secret, 'JBSWY3DPEHPK3PXP');
  assert.equal(parsedUris[1].counter, 42);

  const mockEncrypted = JSON.stringify({
    format: 'mfa-harmony-backup',
    version: 1,
    encrypted: true,
    exportedAt: '2026-12-16T00:00:00Z',
    kdf: { algorithm: 'PBKDF2-HMAC-SHA256', iterations: 100000, saltBase64: 'AA==', keySize: 32 },
    cipher: { algorithm: 'AES-256-GCM', ivBase64: 'AA==', authTagBase64: 'AA==', aad: 'mfa-harmony-backup-v1' },
    payloadBase64: 'AA=='
  });
  assert.equal(BackupSerializer.detectBackupFormat(mockEncrypted), 'mfa-harmony-encrypted');
  assert.equal(BackupSerializer.parseEncryptedEnvelope(mockEncrypted).version, 1);

  // Top-level JSON array backup with plaintext secret & Issuer:account
  const flatArrayJson = '\uFEFF' + JSON.stringify([
    { accountName: 'OpenAI:alice@example.com', secret: 'MTIzNDU2Nzg5MDEyMzQ1Njc4OTA=', time: 1787902985941 },
    { accountName: 'GitHub:octocat', secret: 'JBSWY3DPEHPK3PXP', time: 1782696237366 }
  ]);
  assert.equal(BackupSerializer.detectBackupFormat(flatArrayJson), 'mfa-plain-json');
  const parsedFlat = BackupSerializer.parsePlainJsonBackup(flatArrayJson);
  assert.equal(parsedFlat.length, 2);
  assert.equal(parsedFlat[0].issuer, 'OpenAI');
  assert.equal(parsedFlat[0].accountName, 'alice@example.com');
  assert.equal(Buffer.from(Base32.decodeBase32(parsedFlat[0].secret)).toString('ascii'), '12345678901234567890');
  assert.equal(parsedFlat[1].issuer, 'GitHub');
  assert.equal(parsedFlat[1].accountName, 'octocat');
  assert.equal(parsedFlat[1].secret, 'JBSWY3DPEHPK3PXP');

  // Encrypted secret JSON array (synthetic 48-byte & 32-byte fixtures) must be rejected cleanly
  const encryptedArrayJson = JSON.stringify([
    { accountName: 'Google:test@gmail.com', secret: 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyAhIiMkJSYnKCkqKywtLi8w', time: 1797401972145 },
    { accountName: 'GitHub:test', secret: 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=', time: 1782696237366 }
  ]);
  assert.throws(() => BackupSerializer.parsePlainJsonBackup(encryptedArrayJson), /加密/);
});

// 7. Offline brand icon auto-recognition, custom override, search, and SVG file existence
test('BrandIconCatalog offline auto-recognition and SVG asset completeness', () => {
  // Exact & Chinese aliases
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('GitHub', 'octocat')?.key, 'github');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('阿里云', 'root')?.key, 'aliyun');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('OpenAI', 'alice@126.com')?.key, 'openai');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('Google Cloud', 'dev@gmail.com')?.key, 'googlecloud');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('群晖 NAS', 'admin')?.key, 'synology');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('飞书', 'alice')?.key, 'feishu');

  // Email domain fallback when issuer is generic
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('个人邮箱', 'alice@gmail.com')?.key, 'google');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('工作账号', 'bob@outlook.com')?.key, 'microsoft');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('苹果账号', 'carol@icloud.com')?.key, 'apple');

  // Short alias word boundary: 'example' must NOT falsely match 'x'
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('ExampleApp', 'user@example.com'), null);
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('X', 'user@example.com')?.key, 'x');

  // Custom override & explicit letter mode
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('MyInternal', 'user', 'docker')?.key, 'docker');
  assert.equal(BrandIconCatalog.resolveAccountBrandIcon('GitHub', 'octocat', 'letter'), null);

  // Search works in Chinese and English
  assert.ok(BrandIconCatalog.searchBrandIcons('阿里').some((b) => b.key === 'aliyun'));
  assert.ok(BrandIconCatalog.searchBrandIcons('git').some((b) => b.key === 'github'));

  // Every catalog entry must have a bundled SVG file on disk
  const mediaDir = path.join(projectRoot, 'entry', 'src', 'main', 'resources', 'base', 'media');
  for (const brand of BrandIconCatalog.BRAND_ICON_CATALOG) {
    const svgPath = path.join(mediaDir, `brand_${brand.key}.svg`);
    assert.ok(fs.existsSync(svgPath), `Missing SVG asset: ${svgPath}`);
  }
});

// 7. Static JSON / JSON5 config validation across the project
test('All HarmonyOS JSON/JSON5 config files parse cleanly', () => {
  const jsonFiles = [
    'build-profile.json5',
    'oh-package.json5',
    'hvigor/hvigor-config.json5',
    'AppScope/app.json5',
    'AppScope/resources/base/element/string.json',
    'AppScope/resources/base/media/layered_image.json',
    'entry/build-profile.json5',
    'entry/oh-package.json5',
    'entry/src/main/module.json5',
    'entry/src/main/resources/base/profile/main_pages.json',
    'entry/src/main/resources/base/profile/form_config.json',
    'entry/src/main/resources/base/element/color.json',
    'entry/src/main/resources/base/element/string.json',
    'entry/src/main/resources/zh_CN/element/string.json',
    'entry/src/main/resources/base/media/layered_image.json'
  ];
  for (const rel of jsonFiles) {
    const raw = fs.readFileSync(path.join(projectRoot, rel), 'utf8');
    assert.doesNotThrow(() => JSON.parse(raw), `Invalid JSON in ${rel}`);
  }
});

fs.rmSync(tmpDir, { recursive: true, force: true });
console.log(`\nAll ${passed} test groups passed successfully.`);
