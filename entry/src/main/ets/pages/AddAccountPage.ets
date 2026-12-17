import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import {
  MfaAccount,
  MfaAccountInput,
  OtpAlgorithm,
  OtpCodeSnapshot,
  OtpType,
  VaultData
} from '../model/MfaModels';
import {
  ENCRYPTED_SECRET_ERROR_MSG,
  ParsedSecretResult,
  isLikelyEncryptedSecret,
  parseFlexibleSecret
} from '../core/Base32';
import { generateOtpSnapshot } from '../core/OtpEngine';
import { parseOtpAuthUri } from '../core/OtpAuthUri';
import { VaultRepository } from '../service/VaultRepository';
import { WidgetSyncService } from '../service/WidgetSyncService';

interface AddAccountRouteParams {
  editAccountId?: string;
  scannedUri?: string;
}

interface PastedJsonAccount {
  issuer?: string;
  accountName?: string;
  name?: string;
  secret?: string;
}

@Entry
@Component
struct AddAccountPage {
  @State editAccountId: string = '';
  @State issuer: string = '';
  @State accountName: string = '';
  @State secret: string = '';
  @State note: string = '';
  @State isSaving: boolean = false;
  @State previewNowMs: number = Date.now();

  // Keep standard defaults silently (preserved when editing or importing from otpauth://)
  private otpType: OtpType = 'totp';
  private algorithm: OtpAlgorithm = 'SHA1';
  private digits: number = 6;
  private period: number = 30;
  private counter: number = 0;
  private previewTimer: number = -1;

  private getAppContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const rawParams: Object | undefined = router.getParams();
    if (rawParams) {
      const params: AddAccountRouteParams = rawParams as AddAccountRouteParams;
      if (params.editAccountId && params.editAccountId.length > 0) {
        this.editAccountId = params.editAccountId;
        this.loadAccountForEdit(params.editAccountId);
      } else if (params.scannedUri && params.scannedUri.length > 0) {
        this.handleSmartSecretInput(params.scannedUri, true);
      }
    }
    this.previewTimer = setInterval(() => {
      this.previewNowMs = Date.now();
    }, 1000);
  }

  aboutToDisappear(): void {
    if (this.previewTimer !== -1) {
      clearInterval(this.previewTimer);
      this.previewTimer = -1;
    }
  }

  private async loadAccountForEdit(accountId: string): Promise<void> {
    try {
      const vault: VaultData = await VaultRepository.loadVault(this.getAppContext());
      for (let i = 0; i < vault.accounts.length; i++) {
        const acc: MfaAccount = vault.accounts[i];
        if (acc.id === accountId) {
          this.issuer = acc.issuer;
          this.accountName = acc.accountName;
          this.secret = acc.secret;
          this.otpType = acc.type;
          this.algorithm = acc.algorithm;
          this.digits = acc.digits;
          this.period = acc.period;
          this.counter = acc.counter;
          this.note = acc.note;
          break;
        }
      }
    } catch (err) {
      promptAction.showToast({ message: `加载账号失败: ${String(err)}` });
    }
  }

  private extractOtpAuthUri(raw: string): string | null {
    const lower: string = raw.toLowerCase();
    const idx: number = lower.indexOf('otpauth://');
    if (idx === -1) {
      return null;
    }
    const tail: string = raw.substring(idx);
    const match: RegExpMatchArray | null = tail.match(/^[^\s]+/);
    return match ? match[0] : tail.trim();
  }

  private handleSmartSecretInput(val: string, showFeedback: boolean = false): void {
    const trimmed: string = val.trim();

    // 1. Auto-detect otpauth:// URI pasted directly into the secret input
    const maybeUri: string | null = this.extractOtpAuthUri(trimmed);
    if (maybeUri !== null) {
      try {
        const parsed: MfaAccountInput = parseOtpAuthUri(maybeUri);
        if (parsed.issuer.length > 0) {
          this.issuer = parsed.issuer;
        }
        if (parsed.accountName.length > 0) {
          this.accountName = parsed.accountName;
        }
        this.secret = parsed.secret;
        this.otpType = parsed.type;
        this.algorithm = parsed.algorithm;
        this.digits = parsed.digits;
        this.period = parsed.period;
        this.counter = parsed.counter;
        promptAction.showToast({ message: '已自动识别链接中的账号和密钥' });
        return;
      } catch (_err) {
        // Fall through to plain secret handling if URI is incomplete while typing
      }
    }

    // 2. Auto-detect single JSON entry pasted directly (e.g. {"accountName":"Issuer:user","secret":"..."})
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        const obj: PastedJsonAccount = JSON.parse(trimmed) as PastedJsonAccount;
        if (obj && typeof obj.secret === 'string' && obj.secret.trim().length > 0) {
          const rawLabel: string = (obj.accountName ?? obj.name ?? '').trim();
          const rawIssuer: string = (obj.issuer ?? '').trim();
          if (rawIssuer.length > 0) {
            this.issuer = rawIssuer;
            if (rawLabel.length > 0) {
              this.accountName = rawLabel;
            }
          } else if (rawLabel.length > 0) {
            const colonIdx: number = rawLabel.indexOf(':');
            if (colonIdx !== -1) {
              this.issuer = rawLabel.substring(0, colonIdx).trim();
              this.accountName = rawLabel.substring(colonIdx + 1).trim();
            } else {
              this.issuer = rawLabel;
            }
          }
          this.secret = obj.secret.trim();
          promptAction.showToast({ message: '已自动提取账号和密钥' });
          return;
        }
      } catch (_err) {
        // Not valid JSON, treat as raw secret
      }
    }

    this.secret = val;
    if (showFeedback && trimmed.length > 0) {
      promptAction.showToast({ message: '已自动填入扫描到的密钥' });
    }
  }

  private isEncryptedSecretInput(): boolean {
    return isLikelyEncryptedSecret(this.secret);
  }

  private getSecretBadgeText(): string {
    if (this.isEncryptedSecretInput()) {
      return '加密 secret 无法导入';
    }
    const parsed: ParsedSecretResult | null = parseFlexibleSecret(this.secret);
    if (parsed === null) {
      return '';
    }
    if (parsed.format === 'base32') {
      return '已自动识别';
    }
    return `已自动识别 (${parsed.label})`;
  }

  private computePreview(): OtpCodeSnapshot | null {
    const parsed: ParsedSecretResult | null = parseFlexibleSecret(this.secret);
    if (parsed === null) {
      return null;
    }
    const tempAccount: MfaAccount = {
      id: 'preview',
      issuer: this.issuer.trim() || '预览',
      accountName: this.accountName.trim(),
      secret: parsed.base32Secret,
      type: this.otpType,
      algorithm: this.algorithm,
      digits: this.digits,
      period: this.period,
      counter: this.counter,
      note: '',
      createdAt: 0,
      updatedAt: 0
    };
    try {
      return generateOtpSnapshot(tempAccount, this.previewNowMs);
    } catch (_err) {
      return null;
    }
  }

  private hasValidPreview(): boolean {
    return this.computePreview() !== null;
  }

  private getPreviewFormattedCode(): string {
    const snap: OtpCodeSnapshot | null = this.computePreview();
    return snap ? snap.formattedCode : '--- ---';
  }

  private getPreviewExpiresText(): string {
    const snap: OtpCodeSnapshot | null = this.computePreview();
    return snap ? snap.expiresAtText : '';
  }

  private async handleSave(): Promise<void> {
    if (this.isSaving) {
      return;
    }

    if (this.isEncryptedSecretInput()) {
      promptAction.showToast({ message: ENCRYPTED_SECRET_ERROR_MSG });
      return;
    }

    const parsedSecret: ParsedSecretResult | null = parseFlexibleSecret(this.secret);
    if (parsedSecret === null) {
      promptAction.showToast({ message: '请输入或粘贴密钥' });
      return;
    }

    const cleanIssuer: string = this.issuer.trim();
    const cleanAccount: string = this.accountName.trim();
    const finalIssuer: string = cleanIssuer.length > 0 ? cleanIssuer : (cleanAccount.length > 0 ? cleanAccount : '未命名账号');
    const finalAccount: string = cleanAccount.length > 0 ? cleanAccount : finalIssuer;

    this.isSaving = true;
    try {
      const payload: MfaAccountInput = {
        id: this.editAccountId.length > 0 ? this.editAccountId : undefined,
        issuer: finalIssuer,
        accountName: finalAccount,
        secret: parsedSecret.base32Secret,
        type: this.otpType,
        algorithm: this.algorithm,
        digits: this.digits,
        period: this.period,
        counter: this.counter,
        note: this.note.trim()
      };
      await VaultRepository.upsertAccount(this.getAppContext(), payload);
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: this.editAccountId.length > 0 ? '已保存修改' : '添加成功' });
      router.back();
    } catch (err) {
      promptAction.showToast({ message: `保存失败: ${String(err)}` });
    } finally {
      this.isSaving = false;
    }
  }

  build() {
    Column() {
      // Top Navigation Bar (reserve top-right area for Atomic Service capsule button)
      Row({ space: 10 }) {
        Button('返回')
          .type(ButtonType.Normal)
          .fontSize(14)
          .fontColor('#182431')
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .height(34)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            router.back();
          })

        Text(this.editAccountId.length > 0 ? '编辑密钥' : '手动添加')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#182431')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 116 })

      Scroll() {
        Column({ space: 14 }) {
          // Minimal Account Info Card
          Column({ space: 14 }) {
            Column({ space: 6 }) {
              Text('名称')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#344054')
                .width('100%')
              TextInput({ text: this.issuer, placeholder: '例如：GitHub、Google、阿里云' })
                .height(44)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.issuer = val;
                })
            }
            .width('100%')

            Column({ space: 6 }) {
              Text('账号（选填）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#344054')
                .width('100%')
              TextInput({ text: this.accountName, placeholder: '例如：name@example.com' })
                .height(44)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.accountName = val;
                })
            }
            .width('100%')

            Column({ space: 6 }) {
              Row() {
                Text('密钥')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#344054')
                  .layoutWeight(1)
                if (this.getSecretBadgeText().length > 0) {
                  Text(this.getSecretBadgeText())
                    .fontSize(11)
                    .fontColor(this.isEncryptedSecretInput() ? '#E84026' : '#059669')
                }
              }
              .width('100%')

              TextInput({ text: this.secret, placeholder: '直接粘贴密钥或链接，自动识别格式' })
                .height(44)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.handleSmartSecretInput(val, false);
                })
            }
            .width('100%')

            Column({ space: 6 }) {
              Text('备注（选填）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#344054')
                .width('100%')
              TextInput({ text: this.note, placeholder: '例如：工作账号、主号' })
                .height(44)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.note = val;
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // Live OTP Preview Banner
          if (this.hasValidPreview()) {
            Row() {
              Column() {
                Text('实时验证码预览')
                  .fontSize(12)
                  .fontColor('#0A59F7')
                Text(this.getPreviewFormattedCode())
                  .fontSize(26)
                  .fontWeight(FontWeight.Bold)
                  .letterSpacing(2)
                  .fontColor('#0A59F7')
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(this.getPreviewExpiresText())
                .fontSize(12)
                .fontColor('#475467')
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#E8F0FE')
            .borderRadius(16)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 20 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      // Bottom Save Bar (avoids top-right Atomic Service capsule overlap)
      Row() {
        Button(this.isSaving ? '正在保存...' : (this.editAccountId.length > 0 ? '保存修改' : '保存'))
          .width('100%')
          .height(46)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#0A59F7')
          .borderRadius(23)
          .enabled(!this.isSaving)
          .onClick(() => {
            this.handleSave();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 16 })
      .backgroundColor('#F1F3F5')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F1F3F5')
  }
}
