import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  MfaAccount,
  OtpCodeSnapshot,
  RegisteredFormInfo,
  VaultData,
  WidgetCardPayload,
  WidgetTokenItem
} from '../model/MfaModels';
import { formatClockTime, generateOtpSnapshot } from '../core/OtpEngine';
import { VaultRepository } from './VaultRepository';

const TAG: string = 'WidgetSyncService';
const DOMAIN: number = 0x0A11;

/**
 * Builds fresh OTP snapshots for Minus-One Screen / Home Screen service widgets
 * and pushes updates to all active widget instances via formProvider.updateForm.
 */
export class WidgetSyncService {
  public static getCapacityForForm(formName: string, dimension: string): number {
    if (formName === 'MfaCard4x4' || dimension === '4*4') {
      return 4;
    }
    return 2;
  }

  public static buildWidgetPayload(
    vault: VaultData,
    capacity: number,
    nowMs: number = Date.now()
  ): WidgetCardPayload {
    const selectedAccounts: MfaAccount[] = vault.accounts.slice(0, capacity);

    const items: WidgetTokenItem[] = [];
    for (let i = 0; i < selectedAccounts.length; i++) {
      const acc: MfaAccount = selectedAccounts[i];
      try {
        const snap: OtpCodeSnapshot = generateOtpSnapshot(acc, nowMs);
        items.push({
          id: acc.id,
          issuer: acc.issuer,
          accountName: acc.accountName,
          formattedCode: snap.formattedCode,
          rawCode: snap.code,
          type: acc.type,
          expiresAtText: snap.expiresAtText,
          period: acc.period
        });
      } catch (_err) {
        items.push({
          id: acc.id,
          issuer: acc.issuer,
          accountName: acc.accountName,
          formattedCode: '--- ---',
          rawCode: '',
          type: acc.type,
          expiresAtText: '密钥异常',
          period: acc.period
        });
      }
    }

    return {
      items: items,
      updatedAtText: formatClockTime(nowMs),
      totalAccounts: vault.accounts.length,
      pinnedCount: vault.pinnedWidgetIds.length,
      hasAccounts: vault.accounts.length > 0,
      cardCapacity: capacity
    };
  }

  public static createBindingData(payload: WidgetCardPayload): formBindingData.FormBindingData {
    const dataObj: Record<string, Object> = {
      'itemsJson': JSON.stringify(payload.items),
      'updatedAtText': payload.updatedAtText,
      'totalAccounts': payload.totalAccounts,
      'pinnedCount': payload.pinnedCount,
      'hasAccounts': payload.hasAccounts,
      'cardCapacity': payload.cardCapacity
    };
    return formBindingData.createFormBindingData(dataObj);
  }

  public static async refreshSingleForm(
    context: common.Context,
    formId: string,
    formName: string = 'MfaCard2x4',
    dimension: string = '2*4'
  ): Promise<void> {
    const vault: VaultData = await VaultRepository.loadVault(context);
    const capacity: number = WidgetSyncService.getCapacityForForm(formName, dimension);
    const payload: WidgetCardPayload = WidgetSyncService.buildWidgetPayload(vault, capacity);
    const binding: formBindingData.FormBindingData = WidgetSyncService.createBindingData(payload);
    await formProvider.updateForm(formId, binding);
  }

  public static async refreshAllForms(context: common.Context): Promise<number> {
    const forms: RegisteredFormInfo[] = VaultRepository.loadRegisteredForms(context);
    if (forms.length === 0) {
      return 0;
    }

    const vault: VaultData = await VaultRepository.loadVault(context);
    const nowMs: number = Date.now();
    let successCount: number = 0;

    for (let i = 0; i < forms.length; i++) {
      const form: RegisteredFormInfo = forms[i];
      const capacity: number = WidgetSyncService.getCapacityForForm(form.formName, form.dimension);
      const payload: WidgetCardPayload = WidgetSyncService.buildWidgetPayload(vault, capacity, nowMs);
      const binding: formBindingData.FormBindingData = WidgetSyncService.createBindingData(payload);
      try {
        await formProvider.updateForm(form.formId, binding);
        successCount++;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, `Failed to update form ${form.formId}: ${String(err)}`);
      }
    }
    return successCount;
  }
}
