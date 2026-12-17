import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  MfaAccount,
  MfaAccountInput,
  RegisteredFormInfo,
  VaultData,
  cloneMfaAccount,
  createEmptyVault,
  generateAccountId
} from '../model/MfaModels';
import {
  ENCRYPTED_SECRET_ERROR_MSG,
  ParsedSecretResult,
  isLikelyEncryptedSecret,
  normalizeBase32,
  parseFlexibleSecret
} from '../core/Base32';
import { HuksCryptoService } from './HuksCryptoService';

const TAG: string = 'VaultRepository';
const DOMAIN: number = 0x0A10;
const STORE_NAME: string = 'mfa_vault_prefs';
const KEY_ENCRYPTED_VAULT: string = 'encrypted_vault_v1';
const KEY_REGISTERED_FORMS: string = 'registered_forms_v1';

/**
 * Local encrypted vault repository backed by HUKS AES-256-GCM + ArkData Preferences.
 * Uses removePreferencesFromCacheSync before fresh reads so UIAbility and
 * FormExtensionAbility always observe consistent data.
 */
export class VaultRepository {
  private static getFreshPreferences(context: common.Context): preferences.Preferences {
    const opts: preferences.Options = { name: STORE_NAME };
    try {
      preferences.removePreferencesFromCacheSync(context, opts);
    } catch (_err) {
      // Cache entry may not exist yet
    }
    return preferences.getPreferencesSync(context, opts);
  }

  public static async loadVault(context: common.Context): Promise<VaultData> {
    const prefs: preferences.Preferences = VaultRepository.getFreshPreferences(context);
    const rawValue: preferences.ValueType = prefs.getSync(KEY_ENCRYPTED_VAULT, '');
    const encryptedStr: string = typeof rawValue === 'string' ? rawValue : '';

    if (encryptedStr.length === 0) {
      return createEmptyVault();
    }

    try {
      const jsonStr: string = await HuksCryptoService.decryptText(encryptedStr);
      const parsed: VaultData = JSON.parse(jsonStr) as VaultData;
      const accounts: MfaAccount[] = Array.isArray(parsed.accounts) ? parsed.accounts : [];
      const pinnedIds: string[] = Array.isArray(parsed.pinnedWidgetIds) ? parsed.pinnedWidgetIds : [];
      return {
        version: parsed.version ?? 1,
        accounts: accounts,
        pinnedWidgetIds: pinnedIds,
        updatedAt: parsed.updatedAt ?? Date.now()
      };
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Failed to decrypt vault: ${String(err)}`);
      throw new Error(`本地保险库解密失败，请检查设备密钥状态: ${String(err)}`);
    }
  }

  public static async saveVault(context: common.Context, vault: VaultData): Promise<void> {
    const validIds: Set<string> = new Set<string>();
    for (let i = 0; i < vault.accounts.length; i++) {
      validIds.add(vault.accounts[i].id);
    }
    const cleanedPinned: string[] = [];
    for (let i = 0; i < vault.pinnedWidgetIds.length; i++) {
      const id: string = vault.pinnedWidgetIds[i];
      if (validIds.has(id) && cleanedPinned.indexOf(id) === -1) {
        cleanedPinned.push(id);
      }
    }

    const sanitized: VaultData = {
      version: 1,
      accounts: vault.accounts,
      pinnedWidgetIds: cleanedPinned,
      updatedAt: Date.now()
    };

    const jsonStr: string = JSON.stringify(sanitized);
    const encryptedStr: string = await HuksCryptoService.encryptText(jsonStr);

    const prefs: preferences.Preferences = VaultRepository.getFreshPreferences(context);
    prefs.putSync(KEY_ENCRYPTED_VAULT, encryptedStr);
    await prefs.flush();
  }

  public static async upsertAccount(context: common.Context, input: MfaAccountInput): Promise<MfaAccount> {
    if (isLikelyEncryptedSecret(input.secret)) {
      throw new Error(ENCRYPTED_SECRET_ERROR_MSG);
    }
    const parsedSecret: ParsedSecretResult | null = parseFlexibleSecret(input.secret);
    if (parsedSecret === null) {
      throw new Error('请输入密钥');
    }
    const normalizedSecret: string = parsedSecret.base32Secret;

    const vault: VaultData = await VaultRepository.loadVault(context);
    const now: number = Date.now();
    const safeIssuer: string = input.issuer.trim().length > 0 ? input.issuer.trim() : '未命名服务';
    const safeAccountName: string = input.accountName.trim().length > 0 ? input.accountName.trim() : safeIssuer;
    const safeDigits: number = input.digits >= 6 && input.digits <= 8 ? input.digits : 6;
    const safePeriod: number = input.period >= 10 && input.period <= 300 ? input.period : 30;
    const safeCounter: number = input.counter >= 0 ? input.counter : 0;

    if (input.id && input.id.length > 0) {
      for (let i = 0; i < vault.accounts.length; i++) {
        if (vault.accounts[i].id === input.id) {
          const updated: MfaAccount = {
            id: vault.accounts[i].id,
            issuer: safeIssuer,
            accountName: safeAccountName,
            secret: normalizedSecret,
            type: input.type,
            algorithm: input.algorithm,
            digits: safeDigits,
            period: safePeriod,
            counter: safeCounter,
            note: input.note ?? '',
            iconKey: input.iconKey !== undefined ? input.iconKey : vault.accounts[i].iconKey,
            createdAt: vault.accounts[i].createdAt,
            updatedAt: now
          };
          vault.accounts[i] = updated;
          await VaultRepository.saveVault(context, vault);
          return cloneMfaAccount(updated);
        }
      }
    }

    const created: MfaAccount = {
      id: generateAccountId(),
      issuer: safeIssuer,
      accountName: safeAccountName,
      secret: normalizedSecret,
      type: input.type,
      algorithm: input.algorithm,
      digits: safeDigits,
      period: safePeriod,
      counter: safeCounter,
      note: input.note ?? '',
      iconKey: input.iconKey,
      createdAt: now,
      updatedAt: now
    };
    vault.accounts.unshift(created);
    await VaultRepository.saveVault(context, vault);
    return cloneMfaAccount(created);
  }

  public static async deleteAccount(context: common.Context, accountId: string): Promise<VaultData> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    const remaining: MfaAccount[] = [];
    for (let i = 0; i < vault.accounts.length; i++) {
      if (vault.accounts[i].id !== accountId) {
        remaining.push(vault.accounts[i]);
      }
    }
    const remainingPinned: string[] = [];
    for (let i = 0; i < vault.pinnedWidgetIds.length; i++) {
      if (vault.pinnedWidgetIds[i] !== accountId) {
        remainingPinned.push(vault.pinnedWidgetIds[i]);
      }
    }
    vault.accounts = remaining;
    vault.pinnedWidgetIds = remainingPinned;
    await VaultRepository.saveVault(context, vault);
    return vault;
  }

  public static async incrementHotpCounter(context: common.Context, accountId: string): Promise<MfaAccount | null> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    for (let i = 0; i < vault.accounts.length; i++) {
      if (vault.accounts[i].id === accountId && vault.accounts[i].type === 'hotp') {
        vault.accounts[i].counter += 1;
        vault.accounts[i].updatedAt = Date.now();
        await VaultRepository.saveVault(context, vault);
        return cloneMfaAccount(vault.accounts[i]);
      }
    }
    return null;
  }

  public static async updateAccountIcon(
    context: common.Context,
    accountId: string,
    iconKey: string
  ): Promise<VaultData> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    for (let i = 0; i < vault.accounts.length; i++) {
      if (vault.accounts[i].id === accountId) {
        vault.accounts[i].iconKey = iconKey.trim().length > 0 ? iconKey.trim() : undefined;
        vault.accounts[i].updatedAt = Date.now();
        await VaultRepository.saveVault(context, vault);
        break;
      }
    }
    return vault;
  }

  public static async updatePinnedWidgetIds(context: common.Context, pinnedIds: string[]): Promise<VaultData> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    vault.pinnedWidgetIds = pinnedIds.slice();
    await VaultRepository.saveVault(context, vault);
    return vault;
  }

  public static async mergeImportedAccounts(
    context: common.Context,
    incoming: MfaAccountInput[]
  ): Promise<number[]> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    const existingKeys: Set<string> = new Set<string>();
    for (let i = 0; i < vault.accounts.length; i++) {
      const a: MfaAccount = vault.accounts[i];
      existingKeys.add(`${normalizeBase32(a.secret)}|${a.issuer.toLowerCase()}|${a.accountName.toLowerCase()}`);
    }

    let importedCount: number = 0;
    let skippedCount: number = 0;
    let invalidCount: number = 0;
    const now: number = Date.now();

    for (let i = 0; i < incoming.length; i++) {
      const item: MfaAccountInput = incoming[i];
      const parsedSecret: ParsedSecretResult | null = parseFlexibleSecret(item.secret);
      if (parsedSecret === null) {
        invalidCount++;
        continue;
      }
      const normalizedSecret: string = parsedSecret.base32Secret;
      const safeIssuer: string = item.issuer.trim().length > 0 ? item.issuer.trim() : '未命名服务';
      const safeAccountName: string = item.accountName.trim().length > 0 ? item.accountName.trim() : safeIssuer;
      const dedupKey: string = `${normalizedSecret}|${safeIssuer.toLowerCase()}|${safeAccountName.toLowerCase()}`;
      if (existingKeys.has(dedupKey)) {
        skippedCount++;
        continue;
      }

      const account: MfaAccount = {
        id: generateAccountId(),
        issuer: safeIssuer,
        accountName: safeAccountName,
        secret: normalizedSecret,
        type: item.type === 'hotp' ? 'hotp' : 'totp',
        algorithm: item.algorithm,
        digits: item.digits >= 6 && item.digits <= 8 ? item.digits : 6,
        period: item.period >= 10 && item.period <= 300 ? item.period : 30,
        counter: item.counter >= 0 ? item.counter : 0,
        note: item.note ?? '',
        iconKey: item.iconKey,
        createdAt: now + i,
        updatedAt: now + i
      };
      vault.accounts.push(account);
      existingKeys.add(dedupKey);
      importedCount++;
    }

    if (importedCount > 0) {
      await VaultRepository.saveVault(context, vault);
    }
    return [importedCount, skippedCount, invalidCount];
  }

  public static loadRegisteredForms(context: common.Context): RegisteredFormInfo[] {
    const prefs: preferences.Preferences = VaultRepository.getFreshPreferences(context);
    const rawValue: preferences.ValueType = prefs.getSync(KEY_REGISTERED_FORMS, '[]');
    const jsonStr: string = typeof rawValue === 'string' ? rawValue : '[]';
    try {
      const parsed: RegisteredFormInfo[] = JSON.parse(jsonStr) as RegisteredFormInfo[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (_err) {
      return [];
    }
  }

  public static async registerForm(context: common.Context, formInfoItem: RegisteredFormInfo): Promise<void> {
    const forms: RegisteredFormInfo[] = VaultRepository.loadRegisteredForms(context);
    let updated: boolean = false;
    for (let i = 0; i < forms.length; i++) {
      if (forms[i].formId === formInfoItem.formId) {
        forms[i] = formInfoItem;
        updated = true;
        break;
      }
    }
    if (!updated) {
      forms.push(formInfoItem);
    }
    const prefs: preferences.Preferences = VaultRepository.getFreshPreferences(context);
    prefs.putSync(KEY_REGISTERED_FORMS, JSON.stringify(forms));
    await prefs.flush();
  }

  public static async unregisterForm(context: common.Context, formId: string): Promise<void> {
    const forms: RegisteredFormInfo[] = VaultRepository.loadRegisteredForms(context);
    const next: RegisteredFormInfo[] = [];
    for (let i = 0; i < forms.length; i++) {
      if (forms[i].formId !== formId) {
        next.push(forms[i]);
      }
    }
    const prefs: preferences.Preferences = VaultRepository.getFreshPreferences(context);
    prefs.putSync(KEY_REGISTERED_FORMS, JSON.stringify(next));
    await prefs.flush();
  }
}
