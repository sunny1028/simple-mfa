/**
 * RFC 4648 Base32 encoding and decoding utilities for OTP shared secrets.
 */
const BASE32_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

export function normalizeBase32(input: string): string {
  let cleaned: string = '';
  const upper: string = input.toUpperCase();
  for (let i = 0; i < upper.length; i++) {
    const ch: string = upper.charAt(i);
    if (ch === ' ' || ch === '-' || ch === '\t' || ch === '\r' || ch === '\n') {
      continue;
    }
    if (ch === '=') {
      continue;
    }
    cleaned += ch;
  }
  return cleaned;
}

export function isValidBase32(input: string): boolean {
  const normalized: string = normalizeBase32(input);
  if (normalized.length === 0) {
    return false;
  }
  for (let i = 0; i < normalized.length; i++) {
    if (BASE32_ALPHABET.indexOf(normalized.charAt(i)) === -1) {
      return false;
    }
  }
  return true;
}

export function decodeBase32(input: string): Uint8Array {
  const normalized: string = normalizeBase32(input);
  if (normalized.length === 0) {
    throw new Error('Base32 密钥不能为空');
  }

  const outLength: number = Math.floor((normalized.length * 5) / 8);
  const output: Uint8Array = new Uint8Array(outLength);

  let buffer: number = 0;
  let bitsLeft: number = 0;
  let outIndex: number = 0;

  for (let i = 0; i < normalized.length; i++) {
    const ch: string = normalized.charAt(i);
    const val: number = BASE32_ALPHABET.indexOf(ch);
    if (val === -1) {
      throw new Error(`Base32 密钥包含非法字符: ${ch}`);
    }
    buffer = (buffer << 5) | val;
    bitsLeft += 5;

    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      if (outIndex < outLength) {
        output[outIndex] = (buffer >>> bitsLeft) & 0xFF;
        outIndex++;
      }
    }
  }

  return output;
}

export function encodeBase32(bytes: Uint8Array, withPadding: boolean = false): string {
  if (bytes.length === 0) {
    return '';
  }

  let output: string = '';
  let buffer: number = 0;
  let bitsLeft: number = 0;

  for (let i = 0; i < bytes.length; i++) {
    buffer = (buffer << 8) | (bytes[i] & 0xFF);
    bitsLeft += 8;

    while (bitsLeft >= 5) {
      bitsLeft -= 5;
      output += BASE32_ALPHABET.charAt((buffer >>> bitsLeft) & 0x1F);
    }
  }

  if (bitsLeft > 0) {
    output += BASE32_ALPHABET.charAt((buffer << (5 - bitsLeft)) & 0x1F);
  }

  if (withPadding) {
    while (output.length % 8 !== 0) {
      output += '=';
    }
  }

  return output;
}

export type DetectedSecretFormat = 'base32' | 'hex' | 'base64' | 'text';

export interface ParsedSecretResult {
  base32Secret: string;
  format: DetectedSecretFormat;
  label: string;
}

export const ENCRYPTED_SECRET_ERROR_MSG: string = '检测到加密的 secret，无法直接导入';

const BASE64_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function hexCharToNibble(ch: string): number {
  const code: number = ch.charCodeAt(0);
  if (code >= 48 && code <= 57) {
    return code - 48; // 0-9
  }
  if (code >= 65 && code <= 70) {
    return code - 55; // A-F
  }
  if (code >= 97 && code <= 102) {
    return code - 87; // a-f
  }
  return -1;
}

export function decodeHex(input: string): Uint8Array | null {
  let cleaned: string = '';
  for (let i = 0; i < input.length; i++) {
    const ch: string = input.charAt(i);
    if (ch === ' ' || ch === '-' || ch === ':' || ch === '\t' || ch === '\r' || ch === '\n') {
      continue;
    }
    cleaned += ch;
  }
  if (cleaned.startsWith('0x') || cleaned.startsWith('0X')) {
    cleaned = cleaned.substring(2);
  }
  if (cleaned.length < 2 || cleaned.length % 2 !== 0) {
    return null;
  }

  const output: Uint8Array = new Uint8Array(cleaned.length / 2);
  for (let i = 0; i < cleaned.length; i += 2) {
    const hi: number = hexCharToNibble(cleaned.charAt(i));
    const lo: number = hexCharToNibble(cleaned.charAt(i + 1));
    if (hi === -1 || lo === -1) {
      return null;
    }
    output[i / 2] = (hi << 4) | lo;
  }
  return output;
}

export function decodeBase64Flexible(input: string): Uint8Array | null {
  let cleaned: string = '';
  for (let i = 0; i < input.length; i++) {
    const ch: string = input.charAt(i);
    if (ch === ' ' || ch === '\t' || ch === '\r' || ch === '\n') {
      continue;
    }
    if (ch === '-') {
      cleaned += '+';
    } else if (ch === '_') {
      cleaned += '/';
    } else {
      cleaned += ch;
    }
  }

  if (cleaned.length < 2) {
    return null;
  }

  let paddingCount: number = 0;
  while (cleaned.endsWith('=')) {
    cleaned = cleaned.substring(0, cleaned.length - 1);
    paddingCount++;
    if (paddingCount > 2) {
      return null;
    }
  }

  if (cleaned.length < 2 || cleaned.length % 4 === 1) {
    return null;
  }

  const outLen: number = Math.floor((cleaned.length * 3) / 4);
  if (outLen <= 0) {
    return null;
  }

  const output: Uint8Array = new Uint8Array(outLen);
  let buffer: number = 0;
  let bitsLeft: number = 0;
  let outIdx: number = 0;

  for (let i = 0; i < cleaned.length; i++) {
    const val: number = BASE64_ALPHABET.indexOf(cleaned.charAt(i));
    if (val === -1) {
      return null;
    }
    buffer = (buffer << 6) | val;
    bitsLeft += 6;
    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      if (outIdx < outLen) {
        output[outIdx] = (buffer >>> bitsLeft) & 0xFF;
        outIdx++;
      }
    }
  }

  return output;
}

export function utf8StringToBytes(text: string): Uint8Array {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let codePoint: number = text.charCodeAt(i);
    if (codePoint >= 0xD800 && codePoint <= 0xDBFF && i + 1 < text.length) {
      const next: number = text.charCodeAt(i + 1);
      if (next >= 0xDC00 && next <= 0xDFFF) {
        codePoint = ((codePoint - 0xD800) << 10) + (next - 0xDC00) + 0x10000;
        i++;
      }
    }
    if (codePoint <= 0x7F) {
      bytes.push(codePoint);
    } else if (codePoint <= 0x7FF) {
      bytes.push(0xC0 | (codePoint >>> 6));
      bytes.push(0x80 | (codePoint & 0x3F));
    } else if (codePoint <= 0xFFFF) {
      bytes.push(0xE0 | (codePoint >>> 12));
      bytes.push(0x80 | ((codePoint >>> 6) & 0x3F));
      bytes.push(0x80 | (codePoint & 0x3F));
    } else {
      bytes.push(0xF0 | (codePoint >>> 18));
      bytes.push(0x80 | ((codePoint >>> 12) & 0x3F));
      bytes.push(0x80 | ((codePoint >>> 6) & 0x3F));
      bytes.push(0x80 | (codePoint & 0x3F));
    }
  }
  return new Uint8Array(bytes);
}

function isAllPrintableAscii(bytes: Uint8Array): boolean {
  for (let i = 0; i < bytes.length; i++) {
    const b: number = bytes[i];
    if (b < 0x20 || b > 0x7E) {
      return false;
    }
  }
  return true;
}

function startsWithOpenSslSalted(bytes: Uint8Array): boolean {
  if (bytes.length < 16) {
    return false;
  }
  // "Salted__" = 53 61 6C 74 65 64 5F 5F
  return (
    bytes[0] === 0x53 &&
    bytes[1] === 0x61 &&
    bytes[2] === 0x6C &&
    bytes[3] === 0x74 &&
    bytes[4] === 0x65 &&
    bytes[5] === 0x64 &&
    bytes[6] === 0x5F &&
    bytes[7] === 0x5F
  );
}

/**
 * Detects whether a secret string is likely a proprietary encrypted ciphertext
 * (e.g. AES-ECB/CBC PKCS#7 Base64 blobs exported by closed-ecosystem apps like Alibaba Cloud App)
 * rather than a usable raw OTP shared secret.
 */
export function isLikelyEncryptedSecret(input: string): boolean {
  const trimmed: string = input.trim();
  if (trimmed.length === 0) {
    return false;
  }
  // Standard Base32 or Hex secrets are valid raw keys
  if (isValidBase32(trimmed) || decodeHex(trimmed) !== null) {
    return false;
  }

  const b64Bytes: Uint8Array | null = decodeBase64Flexible(trimmed);
  if (b64Bytes === null) {
    return false;
  }

  if (startsWithOpenSslSalted(b64Bytes)) {
    return true;
  }

  // AES block ciphertext with PKCS#7 padding of any >=16-byte OTP secret is always >= 32 bytes
  // and a multiple of 16 bytes, with high-entropy non-printable binary bytes.
  if (b64Bytes.length >= 32 && b64Bytes.length % 16 === 0 && !isAllPrintableAscii(b64Bytes)) {
    return true;
  }

  return false;
}

/**
 * Auto-detects user-provided OTP secret format (Base32 -> Hex -> Base64 -> UTF-8 text)
 * and normalizes it into canonical Base32 for RFC 4226 / RFC 6238 OTP generation.
 * Rejects encrypted secret ciphertexts so bogus accounts are never imported.
 */
export function parseFlexibleSecret(input: string): ParsedSecretResult | null {
  const trimmed: string = input.trim();
  if (trimmed.length === 0) {
    return null;
  }

  if (isLikelyEncryptedSecret(trimmed)) {
    return null;
  }

  const normalizedB32: string = normalizeBase32(trimmed);
  if (isValidBase32(trimmed) && Math.floor((normalizedB32.length * 5) / 8) >= 1) {
    return {
      base32Secret: normalizedB32,
      format: 'base32',
      label: 'Base32'
    };
  }

  const hexBytes: Uint8Array | null = decodeHex(trimmed);
  if (hexBytes !== null && hexBytes.length > 0) {
    return {
      base32Secret: encodeBase32(hexBytes, false),
      format: 'hex',
      label: 'Hex'
    };
  }

  const b64Bytes: Uint8Array | null = decodeBase64Flexible(trimmed);
  if (b64Bytes !== null && b64Bytes.length > 0) {
    return {
      base32Secret: encodeBase32(b64Bytes, false),
      format: 'base64',
      label: 'Base64'
    };
  }

  const textBytes: Uint8Array = utf8StringToBytes(trimmed);
  if (textBytes.length > 0) {
    return {
      base32Secret: encodeBase32(textBytes, false),
      format: 'text',
      label: '文本'
    };
  }

  return null;
}

export function isSupportedSecret(input: string): boolean {
  return parseFlexibleSecret(input) !== null;
}

export function normalizeSecretToBase32(input: string): string {
  if (isLikelyEncryptedSecret(input)) {
    throw new Error(ENCRYPTED_SECRET_ERROR_MSG);
  }
  const parsed: ParsedSecretResult | null = parseFlexibleSecret(input);
  if (parsed === null) {
    throw new Error('密钥不能为空');
  }
  return parsed.base32Secret;
}
