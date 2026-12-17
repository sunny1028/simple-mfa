export type OtpType = 'totp' | 'hotp';
export type OtpAlgorithm = 'SHA1' | 'SHA256' | 'SHA512';

export interface MfaAccount {
  id: string;
  issuer: string;
  accountName: string;
  secret: string;
  type: OtpType;
  algorithm: OtpAlgorithm;
  digits: number;
  period: number;
  counter: number;
  note: string;
  iconKey?: string;
  createdAt: number;
  updatedAt: number;
}

export interface MfaAccountInput {
  id?: string;
  issuer: string;
  accountName: string;
  secret: string;
  type: OtpType;
  algorithm: OtpAlgorithm;
  digits: number;
  period: number;
  counter: number;
  note?: string;
  iconKey?: string;
}

export interface OtpCodeSnapshot {
  code: string;
  formattedCode: string;
  remainingSeconds: number;
  period: number;
  expiresAtMs: number;
  expiresAtText: string;
}

export interface VaultData {
  version: number;
  accounts: MfaAccount[];
  pinnedWidgetIds: string[];
  updatedAt: number;
}

export interface EncryptedBlobPayload {
  version: number;
  ivBase64: string;
  cipherTextBase64: string;
  authTagBase64: string;
}

export interface WidgetTokenItem {
  id: string;
  issuer: string;
  accountName: string;
  formattedCode: string;
  rawCode: string;
  type: OtpType;
  expiresAtText: string;
  period: number;
}

export interface WidgetCardPayload {
  items: WidgetTokenItem[];
  updatedAtText: string;
  totalAccounts: number;
  pinnedCount: number;
  hasAccounts: boolean;
  cardCapacity: number;
}

export interface RegisteredFormInfo {
  formId: string;
  formName: string;
  dimension: string;
}

export interface ImportSummary {
  importedCount: number;
  skippedCount: number;
  invalidCount: number;
  sourceFormat: string;
}

export function cloneMfaAccount(src: MfaAccount): MfaAccount {
  return {
    id: src.id,
    issuer: src.issuer,
    accountName: src.accountName,
    secret: src.secret,
    type: src.type,
    algorithm: src.algorithm,
    digits: src.digits,
    period: src.period,
    counter: src.counter,
    note: src.note,
    iconKey: src.iconKey,
    createdAt: src.createdAt,
    updatedAt: src.updatedAt
  };
}

export function createEmptyVault(): VaultData {
  return {
    version: 1,
    accounts: [],
    pinnedWidgetIds: [],
    updatedAt: Date.now()
  };
}

export function generateAccountId(): string {
  const nowPart: string = Date.now().toString(36);
  const randA: string = Math.floor(Math.random() * 0x100000000).toString(36);
  const randB: string = Math.floor(Math.random() * 0x100000000).toString(36);
  return `mfa_${nowPart}_${randA}_${randB}`;
}
