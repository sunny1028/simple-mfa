import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RegisteredFormInfo } from '../model/MfaModels';
import { VaultRepository } from '../service/VaultRepository';
import { WidgetSyncService } from '../service/WidgetSyncService';

const TAG: string = 'EntryFormAbility';
const DOMAIN: number = 0x0A20;

interface FormMessagePayload {
  action?: string;
  accountId?: string;
}

export default class EntryFormAbility extends FormExtensionAbility {
  private mapDimensionCodeToString(rawDim: Object | undefined, formName: string): string {
    if (formName === 'MfaCard4x4') {
      return '4*4';
    }
    if (typeof rawDim === 'number') {
      if (rawDim === 4) {
        return '4*4';
      }
      if (rawDim === 3) {
        return '2*4';
      }
    }
    if (typeof rawDim === 'string' && rawDim.length > 0) {
      return rawDim;
    }
    return '2*4';
  }

  private findRegisteredForm(formId: string): RegisteredFormInfo {
    const forms: RegisteredFormInfo[] = VaultRepository.loadRegisteredForms(this.context);
    for (let i = 0; i < forms.length; i++) {
      if (forms[i].formId === formId) {
        return forms[i];
      }
    }
    return {
      formId: formId,
      formName: 'MfaCard2x4',
      dimension: '2*4'
    };
  }

  private async registerAndRefresh(formId: string, formName: string, dimension: string): Promise<void> {
    try {
      await VaultRepository.registerForm(this.context, {
        formId: formId,
        formName: formName,
        dimension: dimension
      });
      await WidgetSyncService.refreshSingleForm(this.context, formId, formName, dimension);
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Failed to register/refresh form ${formId}: ${String(err)}`);
    }
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    hilog.info(DOMAIN, TAG, 'EntryFormAbility onAddForm');
    const params: Record<string, Object> = (want.parameters ?? {}) as Record<string, Object>;
    const formId: string = String(params[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const formName: string = String(params[formInfo.FormParam.NAME_KEY] ?? 'MfaCard2x4');
    const dimension: string = this.mapDimensionCodeToString(
      params[formInfo.FormParam.DIMENSION_KEY],
      formName
    );
    const capacity: number = WidgetSyncService.getCapacityForForm(formName, dimension);

    if (formId.length > 0) {
      this.registerAndRefresh(formId, formName, dimension);
    }

    const initialData: Record<string, Object> = {
      'itemsJson': '[]',
      'updatedAtText': '同步中...',
      'totalAccounts': 0,
      'pinnedCount': 0,
      'hasAccounts': false,
      'cardCapacity': capacity
    };
    return formBindingData.createFormBindingData(initialData);
  }

  onCastToNormalForm(formId: string): void {
    hilog.info(DOMAIN, TAG, `onCastToNormalForm: ${formId}`);
    const info: RegisteredFormInfo = this.findRegisteredForm(formId);
    WidgetSyncService.refreshSingleForm(this.context, formId, info.formName, info.dimension).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, `onCastToNormalForm refresh failed: ${err.message}`);
    });
  }

  onUpdateForm(formId: string): void {
    hilog.info(DOMAIN, TAG, `onUpdateForm: ${formId}`);
    const info: RegisteredFormInfo = this.findRegisteredForm(formId);
    WidgetSyncService.refreshSingleForm(this.context, formId, info.formName, info.dimension).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, `onUpdateForm refresh failed: ${err.message}`);
    });
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(DOMAIN, TAG, `onFormEvent formId=${formId}, message=${message}`);
    let payload: FormMessagePayload = {};
    try {
      payload = JSON.parse(message) as FormMessagePayload;
    } catch (_err) {
      payload = { action: 'refresh' };
    }

    const info: RegisteredFormInfo = this.findRegisteredForm(formId);
    if (payload.action === 'next_hotp' && payload.accountId) {
      VaultRepository.incrementHotpCounter(this.context, payload.accountId)
        .then(() => WidgetSyncService.refreshAllForms(this.context))
        .catch((err: Error) => {
          hilog.error(DOMAIN, TAG, `HOTP widget increment failed: ${err.message}`);
        });
      return;
    }

    WidgetSyncService.refreshSingleForm(this.context, formId, info.formName, info.dimension).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, `onFormEvent refresh failed: ${err.message}`);
    });
  }

  onRemoveForm(formId: string): void {
    hilog.info(DOMAIN, TAG, `onRemoveForm: ${formId}`);
    VaultRepository.unregisterForm(this.context, formId).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, `Failed to unregister form ${formId}: ${err.message}`);
    });
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
