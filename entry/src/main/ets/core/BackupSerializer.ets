import { MfaAccount, MfaAccountInput, OtpAlgorithm, OtpType } from '../model/MfaModels';
import type { ParsedSecretResult } from './Base32';
import {
  ENCRYPTED_SECRET_ERROR_MSG,
  isLikelyEncryptedSecret,
  normalizeBase32,
  parseFlexibleSecret
} from './Base32';
import { buildOtpAuthUri, parseOtpAuthUri } from './OtpAuthUri';

export type BackupFormatKind =
  | 'mfa-harmony-encrypted'
  | 'mfa-plain-json'
  | 'otpauth-uri-list'
  | 'unknown';

export interface EncryptedBackupKdfInfo {
  algorithm: string;
  iterations: number;
  saltBase64: string;
  keySize: number;
}

export interface EncryptedBackupCipherInfo {
  algorithm: string;
  ivBase64: string;
  authTagBase64: string;
  aad: string;
}

export interface HarmonyEncryptedBackupEnvelope {
  format: string;
  version: number;
  encrypted: boolean;
  exportedAt: string;
  kdf: EncryptedBackupKdfInfo;
  cipher: EncryptedBackupCipherInfo;
  payloadBase64: string;
}

export interface PlainBackupAccountEntry {
  type: OtpType;
  issuer: string;
  accountName: string;
  secret: string;
  algorithm: OtpAlgorithm;
  digits: number;
  period: number;
  counter: number;
  note: string;
  iconKey?: string;
}

export interface HarmonyPlainBackup {
  format: string;
  version: number;
  encrypted: boolean;
  exportedAt: string;
  accounts: PlainBackupAccountEntry[];
}

interface FlexibleInfoField {
  secret?: string;
  algo?: string;
  digits?: number;
  period?: number;
  counter?: number;
}

interface FlexibleBackupEntry {
  type?: string;
  issuer?: string;
  service?: string;
  accountName?: string;
  account?: string;
  name?: string;
  label?: string;
  secret?: string;
  key?: string;
  algorithm?: string;
  digits?: number;
  period?: number;
  counter?: number;
  note?: string;
  iconKey?: string;
  info?: FlexibleInfoField;
}

interface FlexibleDbWrapper {
  entries?: FlexibleBackupEntry[];
}

interface GenericBackupHeaderProbe {
  format?: string;
  encrypted?: boolean;
  accounts?: FlexibleBackupEntry[];
  items?: FlexibleBackupEntry[];
  entries?: FlexibleBackupEntry[];
  data?: FlexibleBackupEntry[];
  tokens?: FlexibleBackupEntry[];
  db?: FlexibleDbWrapper;
  secret?: string;
  key?: string;
}

function stripBomAndTrim(rawText: string): string {
  let text: string = rawText;
  if (text.length > 0 && text.charCodeAt(0) === 0xFEFF) {
    text = text.substring(1);
  }
  return text.trim();
}

function extractEntryListFromObject(parsed: GenericBackupHeaderProbe): FlexibleBackupEntry[] | null {
  if (Array.isArray(parsed.accounts)) {
    return parsed.accounts;
  }
  if (Array.isArray(parsed.items)) {
    return parsed.items;
  }
  if (Array.isArray(parsed.entries)) {
    return parsed.entries;
  }
  if (Array.isArray(parsed.data)) {
    return parsed.data;
  }
  if (Array.isArray(parsed.tokens)) {
    return parsed.tokens;
  }
  if (parsed.db && Array.isArray(parsed.db.entries)) {
    return parsed.db.entries;
  }
  if (typeof parsed.secret === 'string' || typeof parsed.key === 'string') {
    return [parsed as FlexibleBackupEntry];
  }
  return null;
}

export function detectBackupFormat(rawText: string): BackupFormatKind {
  const trimmed: string = stripBomAndTrim(rawText);
  if (trimmed.length === 0) {
    return 'unknown';
  }

  if (trimmed.startsWith('[')) {
    try {
      const parsedArr: Object = JSON.parse(trimmed) as Object;
      if (Array.isArray(parsedArr)) {
        return 'mfa-plain-json';
      }
    } catch (_err) {
      return 'unknown';
    }
  }

  if (trimmed.startsWith('{')) {
    try {
      const parsed: GenericBackupHeaderProbe = JSON.parse(trimmed) as GenericBackupHeaderProbe;
      if (parsed.format === 'mfa-harmony-backup' && parsed.encrypted === true) {
        return 'mfa-harmony-encrypted';
      }
      if (extractEntryListFromObject(parsed) !== null) {
        return 'mfa-plain-json';
      }
    } catch (_err) {
      return 'unknown';
    }
  }

  if (trimmed.toLowerCase().indexOf('otpauth://') !== -1) {
    return 'otpauth-uri-list';
  }

  return 'unknown';
}

export function serializePlainJsonBackup(accounts: MfaAccount[]): string {
  const entries: PlainBackupAccountEntry[] = [];
  for (let i = 0; i < accounts.length; i++) {
    const acc: MfaAccount = accounts[i];
    entries.push({
      type: acc.type,
      issuer: acc.issuer,
      accountName: acc.accountName,
      secret: normalizeBase32(acc.secret),
      algorithm: acc.algorithm,
      digits: acc.digits,
      period: acc.period,
      counter: acc.counter,
      note: acc.note,
      iconKey: acc.iconKey
    });
  }

  const backup: HarmonyPlainBackup = {
    format: 'mfa-harmony-backup',
    version: 1,
    encrypted: false,
    exportedAt: new Date().toISOString(),
    accounts: entries
  };
  return JSON.stringify(backup, null, 2);
}

function normalizeBackupAlgo(rawAlgo: string | undefined): OtpAlgorithm {
  if (!rawAlgo) {
    return 'SHA1';
  }
  const upper: string = rawAlgo.toUpperCase().replace('-', '');
  if (upper === 'SHA256') {
    return 'SHA256';
  }
  if (upper === 'SHA512') {
    return 'SHA512';
  }
  return 'SHA1';
}

export function parsePlainJsonBackup(rawJson: string): MfaAccountInput[] {
  const trimmed: string = stripBomAndTrim(rawJson);
  let entries: FlexibleBackupEntry[] | null = null;

  if (trimmed.startsWith('[')) {
    const arr: FlexibleBackupEntry[] = JSON.parse(trimmed) as FlexibleBackupEntry[];
    if (Array.isArray(arr)) {
      entries = arr;
    }
  } else {
    const parsed: GenericBackupHeaderProbe = JSON.parse(trimmed) as GenericBackupHeaderProbe;
    entries = extractEntryListFromObject(parsed);
  }

  if (entries === null) {
    throw new Error('无效的 JSON 备份文件：未找到账号列表');
  }

  const results: MfaAccountInput[] = [];
  let encryptedCount: number = 0;

  for (let i = 0; i < entries.length; i++) {
    const entry: FlexibleBackupEntry = entries[i];
    if (!entry) {
      continue;
    }

    const rawSecret: string = (entry.secret ?? entry.key ?? entry.info?.secret ?? '').trim();
    if (rawSecret.length === 0) {
      continue;
    }

    if (isLikelyEncryptedSecret(rawSecret)) {
      encryptedCount++;
      continue;
    }

    const lowerType: string = (entry.type ?? 'totp').toLowerCase();
    const otpType: OtpType = lowerType === 'hotp' ? 'hotp' : 'totp';

    const parsedSecret: ParsedSecretResult | null = parseFlexibleSecret(rawSecret);
    if (parsedSecret === null) {
      continue;
    }
    const secret: string = parsedSecret.base32Secret;

    let issuer: string = (entry.issuer ?? entry.service ?? '').trim();
    let accountName: string = (entry.accountName ?? entry.account ?? entry.name ?? entry.label ?? '').trim();

    if (issuer.length === 0 && accountName.indexOf(':') !== -1) {
      const colonIdx: number = accountName.indexOf(':');
      issuer = accountName.substring(0, colonIdx).trim();
      accountName = accountName.substring(colonIdx + 1).trim();
    }

    const finalIssuer: string = issuer.length > 0 ? issuer : (accountName.length > 0 ? accountName : '未命名服务');
    const finalAccountName: string = accountName.length > 0 ? accountName : finalIssuer;

    const rawDigits: number = entry.digits ?? entry.info?.digits ?? 6;
    const rawPeriod: number = entry.period ?? entry.info?.period ?? 30;
    const rawCounter: number = entry.counter ?? entry.info?.counter ?? 0;

    results.push({
      issuer: finalIssuer,
      accountName: finalAccountName,
      secret: secret,
      type: otpType,
      algorithm: normalizeBackupAlgo(entry.algorithm ?? entry.info?.algo),
      digits: rawDigits >= 6 && rawDigits <= 8 ? rawDigits : 6,
      period: rawPeriod >= 10 && rawPeriod <= 300 ? rawPeriod : 30,
      counter: rawCounter >= 0 ? rawCounter : 0,
      note: entry.note ?? '',
      iconKey: entry.iconKey
    });
  }

  if (results.length === 0 && encryptedCount > 0) {
    throw new Error(ENCRYPTED_SECRET_ERROR_MSG);
  }
  return results;
}

export function serializeOtpAuthUriList(accounts: MfaAccount[]): string {
  const lines: string[] = [];
  for (let i = 0; i < accounts.length; i++) {
    lines.push(buildOtpAuthUri(accounts[i]));
  }
  return lines.join('\n');
}

export function parseOtpAuthUriList(rawText: string): MfaAccountInput[] {
  const lines: string[] = stripBomAndTrim(rawText).split(/\r?\n/);
  const results: MfaAccountInput[] = [];
  for (let i = 0; i < lines.length; i++) {
    const line: string = lines[i].trim();
    if (line.length === 0 || !line.toLowerCase().startsWith('otpauth://')) {
      continue;
    }
    try {
      results.push(parseOtpAuthUri(line));
    } catch (_err) {
      // Skip malformed lines while retaining valid entries
    }
  }
  return results;
}

export function parseEncryptedEnvelope(rawJson: string): HarmonyEncryptedBackupEnvelope {
  const env: HarmonyEncryptedBackupEnvelope = JSON.parse(stripBomAndTrim(rawJson)) as HarmonyEncryptedBackupEnvelope;
  if (env.format !== 'mfa-harmony-backup' || !env.encrypted || !env.kdf || !env.cipher || !env.payloadBase64) {
    throw new Error('无效的加密备份文件格式');
  }
  return env;
}
