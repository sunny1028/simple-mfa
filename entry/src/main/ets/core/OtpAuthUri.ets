import { MfaAccount, MfaAccountInput, OtpAlgorithm, OtpType } from '../model/MfaModels';
import type { ParsedSecretResult } from './Base32';
import {
  ENCRYPTED_SECRET_ERROR_MSG,
  isLikelyEncryptedSecret,
  normalizeBase32,
  parseFlexibleSecret
} from './Base32';

/**
 * Parser and serializer for standard Key URI Format:
 * otpauth://totp/Issuer:account@example.com?secret=BASE32&issuer=Issuer&algorithm=SHA1&digits=6&period=30
 * otpauth://hotp/Issuer:account@example.com?secret=BASE32&issuer=Issuer&counter=0
 */

function parseQueryParams(query: string): Map<string, string> {
  const params: Map<string, string> = new Map<string, string>();
  if (query.length === 0) {
    return params;
  }
  const pairs: string[] = query.split('&');
  for (let i = 0; i < pairs.length; i++) {
    const pair: string = pairs[i];
    if (pair.length === 0) {
      continue;
    }
    const eqIdx: number = pair.indexOf('=');
    if (eqIdx === -1) {
      params.set(decodeURIComponent(pair).toLowerCase(), '');
    } else {
      const key: string = decodeURIComponent(pair.substring(0, eqIdx)).toLowerCase();
      const rawSlice: string = pair.substring(eqIdx + 1);
      const rawVal: string = key === 'secret' ? rawSlice : rawSlice.replace(/\+/g, '%20');
      let val: string = rawVal;
      try {
        val = decodeURIComponent(rawVal);
      } catch (_e) {
        val = rawVal;
      }
      params.set(key, val);
    }
  }
  return params;
}

function normalizeAlgorithm(raw: string | undefined): OtpAlgorithm {
  if (!raw) {
    return 'SHA1';
  }
  const upper: string = raw.trim().toUpperCase().replace('-', '');
  if (upper === 'SHA256') {
    return 'SHA256';
  }
  if (upper === 'SHA512') {
    return 'SHA512';
  }
  return 'SHA1';
}

export function parseOtpAuthUri(rawUri: string): MfaAccountInput {
  const uri: string = rawUri.trim();
  if (!uri.toLowerCase().startsWith('otpauth://')) {
    throw new Error('无效的二维码或链接：必须以 otpauth:// 开头');
  }

  const withoutScheme: string = uri.substring('otpauth://'.length);
  const slashIdx: number = withoutScheme.indexOf('/');
  if (slashIdx === -1) {
    throw new Error('无效的 otpauth 链接：缺少账号标签');
  }

  const typeRaw: string = withoutScheme.substring(0, slashIdx).toLowerCase();
  let otpType: OtpType = 'totp';
  if (typeRaw === 'totp') {
    otpType = 'totp';
  } else if (typeRaw === 'hotp') {
    otpType = 'hotp';
  } else {
    throw new Error(`不支持的 OTP 类型: ${typeRaw}（仅支持 totp / hotp）`);
  }

  const rest: string = withoutScheme.substring(slashIdx + 1);
  const qIdx: number = rest.indexOf('?');
  const rawLabel: string = qIdx === -1 ? rest : rest.substring(0, qIdx);
  const rawQuery: string = qIdx === -1 ? '' : rest.substring(qIdx + 1);

  let decodedLabel: string = rawLabel;
  try {
    decodedLabel = decodeURIComponent(rawLabel);
  } catch (_e) {
    decodedLabel = rawLabel;
  }

  const params: Map<string, string> = parseQueryParams(rawQuery);
  const rawSecret: string | undefined = params.get('secret');
  if (rawSecret && isLikelyEncryptedSecret(rawSecret)) {
    throw new Error(ENCRYPTED_SECRET_ERROR_MSG);
  }
  const parsedSecret: ParsedSecretResult | null = rawSecret ? parseFlexibleSecret(rawSecret) : null;
  if (parsedSecret === null) {
    throw new Error('无效或缺失的密钥 (secret)');
  }
  const secret: string = parsedSecret.base32Secret;

  let labelIssuer: string = '';
  let accountName: string = decodedLabel.trim();
  const colonIdx: number = decodedLabel.indexOf(':');
  if (colonIdx !== -1) {
    labelIssuer = decodedLabel.substring(0, colonIdx).trim();
    accountName = decodedLabel.substring(colonIdx + 1).trim();
  }

  const paramIssuer: string = (params.get('issuer') ?? '').trim();
  const issuer: string = paramIssuer.length > 0 ? paramIssuer : (labelIssuer.length > 0 ? labelIssuer : '未命名服务');
  if (accountName.length === 0) {
    accountName = issuer;
  }

  const algorithm: OtpAlgorithm = normalizeAlgorithm(params.get('algorithm'));

  const digitsRaw: string | undefined = params.get('digits');
  let digits: number = 6;
  if (digitsRaw) {
    const parsedDigits: number = Number.parseInt(digitsRaw, 10);
    if (parsedDigits >= 6 && parsedDigits <= 8) {
      digits = parsedDigits;
    }
  }

  const periodRaw: string | undefined = params.get('period');
  let period: number = 30;
  if (periodRaw) {
    const parsedPeriod: number = Number.parseInt(periodRaw, 10);
    if (parsedPeriod >= 10 && parsedPeriod <= 300) {
      period = parsedPeriod;
    }
  }

  const counterRaw: string | undefined = params.get('counter');
  let counter: number = 0;
  if (counterRaw) {
    const parsedCounter: number = Number.parseInt(counterRaw, 10);
    if (!Number.isNaN(parsedCounter) && parsedCounter >= 0) {
      counter = parsedCounter;
    }
  }

  return {
    issuer: issuer,
    accountName: accountName,
    secret: secret,
    type: otpType,
    algorithm: algorithm,
    digits: digits,
    period: period,
    counter: counter,
    note: ''
  };
}

export function buildOtpAuthUri(account: MfaAccount): string {
  const issuerEncoded: string = encodeURIComponent(account.issuer);
  const labelRaw: string = account.issuer.length > 0
    ? `${account.issuer}:${account.accountName}`
    : account.accountName;
  const labelEncoded: string = encodeURIComponent(labelRaw);

  const queryParts: string[] = [
    `secret=${encodeURIComponent(normalizeBase32(account.secret))}`,
    `issuer=${issuerEncoded}`,
    `algorithm=${account.algorithm}`,
    `digits=${account.digits}`
  ];

  if (account.type === 'hotp') {
    queryParts.push(`counter=${account.counter}`);
  } else {
    queryParts.push(`period=${account.period}`);
  }

  return `otpauth://${account.type}/${labelEncoded}?${queryParts.join('&')}`;
}
