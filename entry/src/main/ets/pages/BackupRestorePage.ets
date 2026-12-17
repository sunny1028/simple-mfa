import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { ImportSummary, MfaAccount, MfaAccountInput, VaultData } from '../model/MfaModels';
import {
  BackupFormatKind,
  detectBackupFormat,
  parseOtpAuthUriList,
  parsePlainJsonBackup,
  serializeOtpAuthUriList,
  serializePlainJsonBackup
} from '../core/BackupSerializer';
import { BackupCryptoService } from '../service/BackupCryptoService';
import { BackupFileService } from '../service/BackupFileService';
import { VaultRepository } from '../service/VaultRepository';
import { WidgetSyncService } from '../service/WidgetSyncService';

type ExportMode = 'encrypted' | 'plain_json' | 'otpauth_txt';

@Entry
@Component
struct BackupRestorePage {
  @State accounts: MfaAccount[] = [];
  @State exportMode: ExportMode = 'encrypted';
  @State exportPassword: string = '';
  @State exportPasswordConfirm: string = '';
  @State isExporting: boolean = false;

  @State pendingEncryptedRaw: string = '';
  @State importPassword: string = '';
  @State pastedImportText: string = '';
  @State isImporting: boolean = false;
  @State lastSummary: ImportSummary | null = null;

  private getAppContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  onPageShow(): void {
    this.loadVault();
  }

  private async loadVault(): Promise<void> {
    try {
      const vault: VaultData = await VaultRepository.loadVault(this.getAppContext());
      this.accounts = vault.accounts;
    } catch (err) {
      promptAction.showToast({ message: `读取失败: ${String(err)}` });
    }
  }

  private async handleExport(): Promise<void> {
    if (this.isExporting) {
      return;
    }
    if (this.accounts.length === 0) {
      promptAction.showToast({ message: '当前没有可备份的密钥' });
      return;
    }

    if (this.exportMode === 'encrypted') {
      if (this.exportPassword.length < 4) {
        promptAction.showToast({ message: '请设置至少 4 位密码' });
        return;
      }
      if (this.exportPassword !== this.exportPasswordConfirm) {
        promptAction.showToast({ message: '两次输入的密码不一致' });
        return;
      }
    }

    this.isExporting = true;
    try {
      let content: string = '';
      let fileName: string = '';

      if (this.exportMode === 'encrypted') {
        content = await BackupCryptoService.createEncryptedBackup(this.accounts, this.exportPassword);
        fileName = BackupFileService.buildDefaultFileName('mfa_backup_encrypted', 'json');
      } else if (this.exportMode === 'plain_json') {
        content = serializePlainJsonBackup(this.accounts);
        fileName = BackupFileService.buildDefaultFileName('mfa_backup_plain', 'json');
      } else {
        content = serializeOtpAuthUriList(this.accounts);
        fileName = BackupFileService.buildDefaultFileName('mfa_backup_uris', 'txt');
      }

      const savedUri: string | null = await BackupFileService.saveTextToDocument(
        this.getAppContext(),
        fileName,
        content
      );
      if (savedUri) {
        this.exportPassword = '';
        this.exportPasswordConfirm = '';
        promptAction.showToast({ message: `已导出 ${this.accounts.length} 条密钥` });
      }
    } catch (err) {
      promptAction.showToast({ message: `导出失败: ${String(err)}` });
    } finally {
      this.isExporting = false;
    }
  }

  private async handlePickBackupFile(): Promise<void> {
    if (this.isImporting) {
      return;
    }
    try {
      const content: string | null = await BackupFileService.pickAndReadTextDocument(this.getAppContext());
      if (content === null) {
        return;
      }
      await this.processRawImportText(content);
    } catch (err) {
      promptAction.showToast({ message: `读取文件失败: ${String(err)}` });
    }
  }

  private async processRawImportText(rawText: string): Promise<void> {
    const kind: BackupFormatKind = detectBackupFormat(rawText);
    if (kind === 'mfa-harmony-encrypted') {
      this.pendingEncryptedRaw = rawText;
      this.importPassword = '';
      promptAction.showToast({ message: '请输入备份密码' });
      return;
    }

    this.isImporting = true;
    try {
      let incoming: MfaAccountInput[] = [];
      let formatLabel: string = '';

      if (kind === 'mfa-plain-json') {
        incoming = parsePlainJsonBackup(rawText);
        formatLabel = '明文';
      } else if (kind === 'otpauth-uri-list') {
        incoming = parseOtpAuthUriList(rawText);
        formatLabel = 'otpauth';
      } else {
        promptAction.showToast({ message: '无法解析该内容，请检查后重试' });
        return;
      }

      if (incoming.length === 0) {
        promptAction.showToast({ message: '未找到有效的密钥' });
        return;
      }

      const counts: number[] = await VaultRepository.mergeImportedAccounts(this.getAppContext(), incoming);
      this.lastSummary = {
        importedCount: counts[0],
        skippedCount: counts[1],
        invalidCount: counts[2],
        sourceFormat: formatLabel
      };
      this.pastedImportText = '';
      await this.loadVault();
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: `导入完成：新增 ${counts[0]} 项，跳过重复 ${counts[1]} 项` });
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : String(err);
      promptAction.showToast({ message: msg });
    } finally {
      this.isImporting = false;
    }
  }

  private async handleDecryptAndImport(): Promise<void> {
    if (this.pendingEncryptedRaw.length === 0) {
      return;
    }
    if (this.importPassword.length === 0) {
      promptAction.showToast({ message: '请输入密码' });
      return;
    }

    this.isImporting = true;
    try {
      const incoming: MfaAccountInput[] = await BackupCryptoService.decryptEncryptedBackup(
        this.pendingEncryptedRaw,
        this.importPassword
      );
      const counts: number[] = await VaultRepository.mergeImportedAccounts(this.getAppContext(), incoming);
      this.lastSummary = {
        importedCount: counts[0],
        skippedCount: counts[1],
        invalidCount: counts[2],
        sourceFormat: '加密'
      };
      this.pendingEncryptedRaw = '';
      this.importPassword = '';
      await this.loadVault();
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: `导入完成：新增 ${counts[0]} 项，跳过重复 ${counts[1]} 项` });
    } catch (err) {
      promptAction.showToast({ message: String(err) });
    } finally {
      this.isImporting = false;
    }
  }

  @Builder
  private ModeOption(label: string, mode: ExportMode) {
    Button(label)
      .type(ButtonType.Normal)
      .fontSize(13)
      .fontWeight(this.exportMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.exportMode === mode ? '#FFFFFF' : '#475467')
      .backgroundColor(this.exportMode === mode ? '#0A59F7' : '#F2F4F7')
      .borderRadius(16)
      .height(36)
      .layoutWeight(1)
      .onClick(() => {
        this.exportMode = mode;
      })
  }

  build() {
    Column() {
      // Top Nav Bar (reserve top-right area for Atomic Service capsule button)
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

        Text('备份与恢复')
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
          // Export Section
          Column({ space: 12 }) {
            Row() {
              Text('导出备份')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#182431')
                .layoutWeight(1)

              Text(`共 ${this.accounts.length} 条`)
                .fontSize(12)
                .fontColor('#0A59F7')
                .backgroundColor('#E8F0FE')
                .borderRadius(10)
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            }
            .width('100%')

            Row({ space: 8 }) {
              this.ModeOption('加密', 'encrypted')
              this.ModeOption('明文', 'plain_json')
              this.ModeOption('otpauth', 'otpauth_txt')
            }
            .width('100%')

            if (this.exportMode === 'encrypted') {
              TextInput({ text: this.exportPassword, placeholder: '设置备份密码（至少 4 位）' })
                .type(InputType.Password)
                .height(42)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.exportPassword = val;
                })

              TextInput({ text: this.exportPasswordConfirm, placeholder: '再次输入密码确认' })
                .type(InputType.Password)
                .height(42)
                .fontSize(14)
                .backgroundColor('#F8FAFC')
                .borderRadius(10)
                .onChange((val: string) => {
                  this.exportPasswordConfirm = val;
                })
            }

            Button(this.isExporting ? '正在导出...' : '导出备份')
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#0A59F7')
              .borderRadius(22)
              .enabled(!this.isExporting)
              .onClick(() => {
                this.handleExport();
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // Restore Section
          Column({ space: 12 }) {
            Text('恢复导入')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#182431')
              .width('100%')

            Button(this.isImporting ? '正在导入...' : '选择文件导入')
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0A59F7')
              .backgroundColor('#E8F0FE')
              .borderRadius(22)
              .enabled(!this.isImporting)
              .onClick(() => {
                this.handlePickBackupFile();
              })

            // Password prompt card when an encrypted backup file is selected
            if (this.pendingEncryptedRaw.length > 0) {
              Column({ space: 10 }) {
                Text('请输入备份密码')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#0A59F7')
                  .width('100%')

                TextInput({ text: this.importPassword, placeholder: '输入导出时设置的密码' })
                  .type(InputType.Password)
                  .height(42)
                  .fontSize(14)
                  .backgroundColor('#FFFFFF')
                  .borderRadius(10)
                  .onChange((val: string) => {
                    this.importPassword = val;
                  })

                Row({ space: 10 }) {
                  Button('取消')
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .fontColor('#475467')
                    .backgroundColor('#FFFFFF')
                    .borderRadius(19)
                    .onClick(() => {
                      this.pendingEncryptedRaw = '';
                      this.importPassword = '';
                    })

                  Button('确认导入')
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#0A59F7')
                    .borderRadius(19)
                    .enabled(!this.isImporting)
                    .onClick(() => {
                      this.handleDecryptAndImport();
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor('#EFF5FF')
              .borderRadius(12)
            }

            Divider().color('#F2F4F7')

            TextArea({
              text: this.pastedImportText,
              placeholder: '或直接粘贴备份内容'
            })
              .height(88)
              .fontSize(12)
              .backgroundColor('#F8FAFC')
              .borderRadius(10)
              .onChange((val: string) => {
                this.pastedImportText = val;
              })

            Button('从粘贴内容导入')
              .width('100%')
              .height(40)
              .fontSize(13)
              .fontColor('#182431')
              .backgroundColor('#F2F4F7')
              .borderRadius(20)
              .enabled(!this.isImporting && this.pastedImportText.trim().length > 0)
              .onClick(() => {
                this.processRawImportText(this.pastedImportText);
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // Last Import Summary
          if (this.lastSummary !== null) {
            Column({ space: 4 }) {
              Text('导入结果')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#059669')
                .width('100%')
              Text(
                `新增 ${this.lastSummary.importedCount} 项 · 跳过重复 ${this.lastSummary.skippedCount} 项`
              )
                .fontSize(12)
                .fontColor('#344054')
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#ECFDF3')
            .borderRadius(16)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F1F3F5')
  }
}
