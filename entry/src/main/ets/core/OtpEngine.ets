import { MfaAccount, OtpAlgorithm, OtpCodeSnapshot } from '../model/MfaModels';
import { decodeBase32, normalizeSecretToBase32 } from './Base32';
import { hmac } from './HashHmac';

/**
 * RFC 4226 (HOTP) and RFC 6238 (TOTP) One-Time Password engine.
 */

function counterToBigEndianBytes(counter: number): Uint8Array {
  const bytes: Uint8Array = new Uint8Array(8);
  const hi: number = Math.floor(counter / 0x100000000);
  const lo: number = counter >>> 0;
  const view: DataView = new DataView(bytes.buffer);
  view.setUint32(0, hi, false);
  view.setUint32(4, lo, false);
  return bytes;
}

export function generateHotpFromKey(
  keyBytes: Uint8Array,
  counter: number,
  digits: number = 6,
  algorithm: OtpAlgorithm = 'SHA1'
): string {
  const safeDigits: number = digits >= 6 && digits <= 8 ? digits : 6;
  const counterBytes: Uint8Array = counterToBigEndianBytes(counter);
  const digest: Uint8Array = hmac(algorithm, keyBytes, counterBytes);

  const offset: number = digest[digest.length - 1] & 0x0F;
  const binaryCode: number =
    (((digest[offset] & 0x7F) << 24) |
      ((digest[offset + 1] & 0xFF) << 16) |
      ((digest[offset + 2] & 0xFF) << 8) |
      (digest[offset + 3] & 0xFF)) >>> 0;

  let mod: number = 1;
  for (let i = 0; i < safeDigits; i++) {
    mod *= 10;
  }
  const otpNum: number = binaryCode % mod;
  return otpNum.toString().padStart(safeDigits, '0');
}

export function generateTotpFromKey(
  keyBytes: Uint8Array,
  timestampMs: number = Date.now(),
  period: number = 30,
  digits: number = 6,
  algorithm: OtpAlgorithm = 'SHA1'
): string {
  const safePeriod: number = period > 0 ? period : 30;
  const step: number = Math.floor(Math.floor(timestampMs / 1000) / safePeriod);
  return generateHotpFromKey(keyBytes, step, digits, algorithm);
}

export function formatOtpCode(code: string): string {
  if (code.length === 6) {
    return `${code.substring(0, 3)} ${code.substring(3)}`;
  }
  if (code.length === 8) {
    return `${code.substring(0, 4)} ${code.substring(4)}`;
  }
  if (code.length === 7) {
    return `${code.substring(0, 3)} ${code.substring(3)}`;
  }
  return code;
}

export function formatClockTime(timestampMs: number): string {
  const d: Date = new Date(timestampMs);
  const hh: string = d.getHours().toString().padStart(2, '0');
  const mm: string = d.getMinutes().toString().padStart(2, '0');
  const ss: string = d.getSeconds().toString().padStart(2, '0');
  return `${hh}:${mm}:${ss}`;
}

export function generateOtpSnapshot(account: MfaAccount, nowMs: number = Date.now()): OtpCodeSnapshot {
  const keyBytes: Uint8Array = decodeBase32(normalizeSecretToBase32(account.secret));
  const safePeriod: number = account.period > 0 ? account.period : 30;

  if (account.type === 'hotp') {
    const code: string = generateHotpFromKey(keyBytes, account.counter, account.digits, account.algorithm);
    return {
      code: code,
      formattedCode: formatOtpCode(code),
      remainingSeconds: 0,
      period: 0,
      expiresAtMs: 0,
      expiresAtText: `计数 #${account.counter}`
    };
  }

  const nowSec: number = Math.floor(nowMs / 1000);
  const step: number = Math.floor(nowSec / safePeriod);
  const elapsed: number = nowSec % safePeriod;
  const remaining: number = safePeriod - elapsed;
  const expiresAtMs: number = (step + 1) * safePeriod * 1000;
  const code: string = generateHotpFromKey(keyBytes, step, account.digits, account.algorithm);

  return {
    code: code,
    formattedCode: formatOtpCode(code),
    remainingSeconds: remaining,
    period: safePeriod,
    expiresAtMs: expiresAtMs,
    expiresAtText: `有效至 ${formatClockTime(expiresAtMs)}`
  };
}
