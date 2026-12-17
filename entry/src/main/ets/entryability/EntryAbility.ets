import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { WidgetSyncService } from '../service/WidgetSyncService';

const TAG: string = 'EntryAbility';
const DOMAIN: number = 0x0A01;

export default class EntryAbility extends UIAbility {
  private initialTargetPage: string = 'pages/Index';

  private extractTargetPageFromWant(want: Want): string {
    if (!want.parameters) {
      return 'pages/Index';
    }
    const params: Record<string, Object> = want.parameters as Record<string, Object>;
    const rawTarget: Object | undefined = params['targetPage'];
    if (typeof rawTarget === 'string' && rawTarget.startsWith('pages/')) {
      return rawTarget;
    }
    const rawParamsStr: Object | undefined = params['params'];
    if (typeof rawParamsStr === 'string' && rawParamsStr.length > 0) {
      try {
        const parsed: Record<string, Object> = JSON.parse(rawParamsStr) as Record<string, Object>;
        const nestedTarget: Object | undefined = parsed['targetPage'];
        if (typeof nestedTarget === 'string' && nestedTarget.startsWith('pages/')) {
          return nestedTarget;
        }
      } catch (_err) {
        // Ignore malformed params JSON
      }
    }
    // If launched via formConfigAbility from system widget editor, open Index
    if (params['ohos.extra.param.key.form_identity'] !== undefined) {
      return 'pages/Index';
    }
    return 'pages/Index';
  }

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    this.initialTargetPage = this.extractTargetPageFromWant(want);
    AppStorage.setOrCreate<string>('pendingRoutePage', this.initialTargetPage === 'pages/Index' ? '' : this.initialTargetPage);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onNewWant');
    const target: string = this.extractTargetPageFromWant(want);
    if (target !== 'pages/Index') {
      AppStorage.setOrCreate<string>('pendingRoutePage', target);
      AppStorage.setOrCreate<number>('pendingRouteNonce', Date.now());
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err && err.code) {
        hilog.error(DOMAIN, TAG, `Failed to load Index page: ${JSON.stringify(err)}`);
        return;
      }
      hilog.info(DOMAIN, TAG, 'Succeeded in loading Index page');
    });
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground');
    WidgetSyncService.refreshAllForms(this.context).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, `Background widget sync skipped: ${err.message}`);
    });
  }
}
