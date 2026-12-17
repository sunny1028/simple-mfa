import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { MfaAccount, MfaAccountInput, VaultData } from '../model/MfaModels';
import { parseOtpAuthUri } from '../core/OtpAuthUri';
import {
  BackupFormatKind,
  detectBackupFormat,
  parseOtpAuthUriList,
  parsePlainJsonBackup
} from '../core/BackupSerializer';
import {
  BrandIconMeta,
  LETTER_ICON_KEY,
  resolveAccountBrandIcon,
  searchBrandIcons
} from '../core/BrandIconCatalog';
import { BackupCryptoService } from '../service/BackupCryptoService';
import { BackupFileService } from '../service/BackupFileService';
import { VaultRepository } from '../service/VaultRepository';
import { ScanService } from '../service/ScanService';
import { WidgetSyncService } from '../service/WidgetSyncService';
import { MfaTokenCard } from '../components/MfaTokenCard';
import { EmptyVaultView } from '../components/EmptyVaultView';
import { getBrandIconResource } from '../components/BrandIconResources';

@Entry
@Component
struct Index {
  @State accounts: MfaAccount[] = [];
  @State searchKeyword: string = '';
  @State nowMs: number = Date.now();
  @State isLoading: boolean = true;
  @State isRestoring: boolean = false;
  @State pendingEncryptedBackup: string = '';
  @State restorePassword: string = '';
  @State iconPickerAccount: MfaAccount | null = null;
  @State iconSearchKeyword: string = '';
  @StorageLink('pendingRoutePage') @Watch('onPendingRouteChanged') pendingRoutePage: string = '';
  @StorageLink('pendingRouteNonce') @Watch('onPendingRouteChanged') pendingRouteNonce: number = 0;

  private tickTimerId: number = -1;

  private getAppContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  onPendingRouteChanged(): void {
    if (this.pendingRoutePage.length > 0 && this.pendingRoutePage !== 'pages/Index') {
      const target: string = this.pendingRoutePage;
      this.pendingRoutePage = '';
      router.pushUrl({ url: target }).catch(() => {});
    }
  }

  aboutToAppear(): void {
    this.onPendingRouteChanged();
  }

  onPageShow(): void {
    this.loadVaultData();
    this.startTicker();
    this.onPendingRouteChanged();
  }

  onPageHide(): void {
    this.stopTicker();
  }

  aboutToDisappear(): void {
    this.stopTicker();
  }

  private startTicker(): void {
    this.stopTicker();
    this.nowMs = Date.now();
    this.tickTimerId = setInterval(() => {
      this.nowMs = Date.now();
    }, 1000);
  }

  private stopTicker(): void {
    if (this.tickTimerId !== -1) {
      clearInterval(this.tickTimerId);
      this.tickTimerId = -1;
    }
  }

  private async loadVaultData(): Promise<void> {
    this.isLoading = true;
    try {
      const vault: VaultData = await VaultRepository.loadVault(this.getAppContext());
      this.accounts = vault.accounts;
      this.nowMs = Date.now();
    } catch (err) {
      promptAction.showToast({ message: `读取密钥失败: ${String(err)}` });
    } finally {
      this.isLoading = false;
    }
  }

  private getFilteredAccounts(): MfaAccount[] {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return this.accounts;
    }
    const result: MfaAccount[] = [];
    for (let i = 0; i < this.accounts.length; i++) {
      const acc: MfaAccount = this.accounts[i];
      if (
        acc.issuer.toLowerCase().indexOf(kw) !== -1 ||
        acc.accountName.toLowerCase().indexOf(kw) !== -1 ||
        acc.note.toLowerCase().indexOf(kw) !== -1
      ) {
        result.push(acc);
      }
    }
    return result;
  }

  private async handleCopyCode(code: string, _issuer: string): Promise<void> {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, code);
      const board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      await board.setData(data);
      promptAction.showToast({ message: `已复制：${code}` });
    } catch (err) {
      promptAction.showToast({ message: `复制失败: ${String(err)}` });
    }
  }

  private async handleIncrementHotp(accountId: string): Promise<void> {
    try {
      await VaultRepository.incrementHotpCounter(this.getAppContext(), accountId);
      await this.loadVaultData();
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: '已生成下一组验证码' });
    } catch (err) {
      promptAction.showToast({ message: `刷新失败: ${String(err)}` });
    }
  }

  private handleDeleteAccount(account: MfaAccount): void {
    AlertDialog.show({
      title: '删除密钥',
      message: `确定要删除「${account.issuer}」吗？删除后将无法找回。`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#E84026',
        action: () => {
          this.performDelete(account.id);
        }
      }
    });
  }

  private async performDelete(accountId: string): Promise<void> {
    try {
      const vault: VaultData = await VaultRepository.deleteAccount(this.getAppContext(), accountId);
      this.accounts = vault.accounts;
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: '已删除' });
    } catch (err) {
      promptAction.showToast({ message: `删除失败: ${String(err)}` });
    }
  }

  private handleOpenIconPicker(account: MfaAccount): void {
    this.iconPickerAccount = account;
    this.iconSearchKeyword = '';
  }

  private isBrandSelectedForPicker(brandKey: string): boolean {
    if (this.iconPickerAccount === null) {
      return false;
    }
    const resolved: BrandIconMeta | null = resolveAccountBrandIcon(
      this.iconPickerAccount.issuer,
      this.iconPickerAccount.accountName,
      this.iconPickerAccount.iconKey
    );
    return resolved !== null && resolved.key === brandKey;
  }

  private isAutoModeSelected(): boolean {
    if (this.iconPickerAccount === null) {
      return false;
    }
    return !this.iconPickerAccount.iconKey || this.iconPickerAccount.iconKey.length === 0;
  }

  private isLetterModeSelected(): boolean {
    if (this.iconPickerAccount === null) {
      return false;
    }
    return this.iconPickerAccount.iconKey === LETTER_ICON_KEY;
  }

  private async handleSelectIcon(iconKey: string): Promise<void> {
    if (this.iconPickerAccount === null) {
      return;
    }
    const targetId: string = this.iconPickerAccount.id;
    try {
      const vault: VaultData = await VaultRepository.updateAccountIcon(this.getAppContext(), targetId, iconKey);
      this.accounts = vault.accounts;
      this.iconPickerAccount = null;
      this.iconSearchKeyword = '';
      promptAction.showToast({ message: '已更新图标' });
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : String(err);
      promptAction.showToast({ message: `更新图标失败: ${msg}` });
    }
  }

  private async handleScanAdd(): Promise<void> {
    try {
      const scannedText: string | null = await ScanService.scanQrCode(this.getAppContext());
      if (!scannedText || scannedText.trim().length === 0) {
        return;
      }
      const trimmed: string = scannedText.trim();
      if (trimmed.toLowerCase().startsWith('otpauth://')) {
        parseOtpAuthUri(trimmed);
      }
      router.pushUrl({
        url: 'pages/AddAccountPage',
        params: {
          scannedUri: trimmed
        }
      }).catch(() => {});
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : String(err);
      promptAction.showToast({ message: msg });
    }
  }

  private async handleDirectFileRestore(): Promise<void> {
    if (this.isRestoring) {
      return;
    }
    try {
      const content: string | null = await BackupFileService.pickAndReadTextDocument(this.getAppContext());
      if (content === null) {
        return;
      }

      const kind: BackupFormatKind = detectBackupFormat(content);
      if (kind === 'mfa-harmony-encrypted') {
        this.pendingEncryptedBackup = content;
        this.restorePassword = '';
        return;
      }

      this.isRestoring = true;
      let incoming: MfaAccountInput[] = [];
      if (kind === 'mfa-plain-json') {
        incoming = parsePlainJsonBackup(content);
      } else if (kind === 'otpauth-uri-list') {
        incoming = parseOtpAuthUriList(content);
      } else {
        promptAction.showToast({ message: '无法解析该文件，请检查后重试' });
        return;
      }

      if (incoming.length === 0) {
        promptAction.showToast({ message: '未找到有效的密钥' });
        return;
      }

      const counts: number[] = await VaultRepository.mergeImportedAccounts(this.getAppContext(), incoming);
      await this.loadVaultData();
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: `恢复完成：新增 ${counts[0]} 项` });
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : String(err);
      promptAction.showToast({ message: msg });
    } finally {
      this.isRestoring = false;
    }
  }

  private async handleConfirmEncryptedRestore(): Promise<void> {
    if (this.isRestoring || this.pendingEncryptedBackup.length === 0) {
      return;
    }
    if (this.restorePassword.length === 0) {
      promptAction.showToast({ message: '请输入备份密码' });
      return;
    }

    this.isRestoring = true;
    try {
      const incoming: MfaAccountInput[] = await BackupCryptoService.decryptEncryptedBackup(
        this.pendingEncryptedBackup,
        this.restorePassword
      );
      const counts: number[] = await VaultRepository.mergeImportedAccounts(this.getAppContext(), incoming);
      this.pendingEncryptedBackup = '';
      this.restorePassword = '';
      await this.loadVaultData();
      await WidgetSyncService.refreshAllForms(this.getAppContext());
      promptAction.showToast({ message: `恢复完成：新增 ${counts[0]} 项` });
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : String(err);
      promptAction.showToast({ message: msg });
    } finally {
      this.isRestoring = false;
    }
  }

  private openManualAdd(): void {
    router.pushUrl({ url: 'pages/AddAccountPage' }).catch(() => {});
  }

  private openBackupRestore(): void {
    router.pushUrl({ url: 'pages/BackupRestorePage' }).catch(() => {});
  }

  @Builder
  private DeleteSwipeAction(account: MfaAccount) {
    Button('删除')
      .type(ButtonType.Normal)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFFFFF')
      .backgroundColor('#E84026')
      .borderRadius(12)
      .height('100%')
      .padding({ left: 16, right: 16 })
      .margin({ left: 8 })
      .onClick(() => {
        this.handleDeleteAccount(account);
      })
  }

  build() {
    Stack() {
      Column() {
        // Single-row compact header (reserve top-right area for Atomic Service capsule button)
        Row({ space: 10 }) {
          Text('极简MFA')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#182431')
            .maxLines(1)

          Button('备份/恢复')
            .type(ButtonType.Capsule)
            .fontSize(12)
            .fontColor('#475467')
            .backgroundColor('#FFFFFF')
            .height(28)
            .padding({ left: 10, right: 10 })
            .onClick(() => {
              this.openBackupRestore();
            })
        }
        .width('100%')
        .height(50)
        .alignItems(VerticalAlign.Center)
        .padding({ left: 14, right: 116 })

        // Compact search bar
        if (this.accounts.length > 0) {
          Search({ value: this.searchKeyword, placeholder: '搜索名称或账号...' })
            .height(36)
            .backgroundColor('#FFFFFF')
            .placeholderColor('#98A2B3')
            .fontColor('#182431')
            .margin({ left: 12, right: 12, bottom: 8 })
            .onChange((value: string) => {
              this.searchKeyword = value;
            })
        }

        // Main list or empty state
        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(34)
              .height(34)
              .color('#0A59F7')
            Text('加载中...')
              .fontSize(13)
              .fontColor('#667085')
              .margin({ top: 8 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.accounts.length === 0) {
          Scroll() {
            EmptyVaultView({
              onScanClick: () => {
                this.handleScanAdd();
              },
              onManualAddClick: () => {
                this.openManualAdd();
              },
              onRestoreClick: () => {
                this.handleDirectFileRestore();
              }
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          List({ space: 8 }) {
            ForEach(
              this.getFilteredAccounts(),
              (item: MfaAccount) => {
                ListItem() {
                  MfaTokenCard({
                    account: item,
                    nowMs: this.nowMs,
                    onCopyCode: (code: string, issuer: string) => {
                      this.handleCopyCode(code, issuer);
                    },
                    onIncrementHotp: (id: string) => {
                      this.handleIncrementHotp(id);
                    },
                    onDelete: (acc: MfaAccount) => {
                      this.handleDeleteAccount(acc);
                    },
                    onIconClick: (acc: MfaAccount) => {
                      this.handleOpenIconPicker(acc);
                    }
                  })
                }
                .swipeAction({
                  end: {
                    builder: () => {
                      this.DeleteSwipeAction(item);
                    }
                  }
                })
              },
              (item: MfaAccount) => `${item.id}_${item.updatedAt}`
            )
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 12, right: 12, bottom: 8 })
          .scrollBar(BarState.Off)
        }

        // Compact bottom action bar (hidden when vault is empty to avoid duplicate buttons)
        if (!this.isLoading && this.accounts.length > 0) {
          Row({ space: 10 }) {
            Button('扫码添加')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .backgroundColor('#0A59F7')
              .fontColor('#FFFFFF')
              .borderRadius(21)
              .onClick(() => {
                this.handleScanAdd();
              })

            Button('手动添加')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .backgroundColor('#FFFFFF')
              .fontColor('#0A59F7')
              .border({ width: 1, color: '#0A59F7' })
              .borderRadius(21)
              .onClick(() => {
                this.openManualAdd();
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 12 })
          .backgroundColor('#F1F3F5')
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F1F3F5')

      // Password overlay when restoring an encrypted backup directly from empty state
      if (this.pendingEncryptedBackup.length > 0) {
        Column() {
          Column({ space: 12 }) {
            Text('请输入备份密码')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#182431')
              .width('100%')

            TextInput({ text: this.restorePassword, placeholder: '输入导出时设置的密码' })
              .type(InputType.Password)
              .height(42)
              .fontSize(14)
              .backgroundColor('#F8FAFC')
              .borderRadius(10)
              .onChange((val: string) => {
                this.restorePassword = val;
              })

            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1)
                .height(40)
                .fontSize(14)
                .fontColor('#475467')
                .backgroundColor('#F2F4F7')
                .borderRadius(20)
                .onClick(() => {
                  this.pendingEncryptedBackup = '';
                  this.restorePassword = '';
                })

              Button(this.isRestoring ? '正在导入...' : '确认导入')
                .layoutWeight(1)
                .height(40)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor('#0A59F7')
                .borderRadius(20)
                .enabled(!this.isRestoring)
                .onClick(() => {
                  this.handleConfirmEncryptedRestore();
                })
            }
            .width('100%')
          }
          .width('86%')
          .padding(18)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      // Offline Brand Icon Picker bottom sheet (triggered by tapping any item's icon)
      if (this.iconPickerAccount !== null) {
        Column() {
          // Tap dim area above sheet to close
          Blank()
            .width('100%')
            .layoutWeight(1)
            .onClick(() => {
              this.iconPickerAccount = null;
              this.iconSearchKeyword = '';
            })

          Column({ space: 10 }) {
            Row() {
              Text(`更换图标 · ${this.iconPickerAccount.issuer}`)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#182431')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)

              Button('关闭')
                .type(ButtonType.Normal)
                .fontSize(13)
                .fontColor('#475467')
                .backgroundColor('#F2F4F7')
                .borderRadius(14)
                .height(30)
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.iconPickerAccount = null;
                  this.iconSearchKeyword = '';
                })
            }
            .width('100%')

            Search({ value: this.iconSearchKeyword, placeholder: '搜索图标（如 GitHub、阿里云、Google）' })
              .height(36)
              .backgroundColor('#F2F4F7')
              .placeholderColor('#98A2B3')
              .fontColor('#182431')
              .onChange((val: string) => {
                this.iconSearchKeyword = val;
              })

            Row({ space: 8 }) {
              Button('自动识别')
                .type(ButtonType.Normal)
                .fontSize(12)
                .fontColor(this.isAutoModeSelected() ? '#FFFFFF' : '#475467')
                .backgroundColor(this.isAutoModeSelected() ? '#0A59F7' : '#F2F4F7')
                .borderRadius(14)
                .height(30)
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.handleSelectIcon('');
                })

              Button('使用首字母')
                .type(ButtonType.Normal)
                .fontSize(12)
                .fontColor(this.isLetterModeSelected() ? '#FFFFFF' : '#475467')
                .backgroundColor(this.isLetterModeSelected() ? '#0A59F7' : '#F2F4F7')
                .borderRadius(14)
                .height(30)
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.handleSelectIcon(LETTER_ICON_KEY);
                })
            }
            .width('100%')

            Grid() {
              ForEach(
                searchBrandIcons(this.iconSearchKeyword),
                (brand: BrandIconMeta) => {
                  GridItem() {
                    Column({ space: 5 }) {
                      Stack() {
                        Circle()
                          .width(40)
                          .height(40)
                          .fill(brand.color)

                        if (getBrandIconResource(brand.key) !== null) {
                          Image(getBrandIconResource(brand.key) as Resource)
                            .width(22)
                            .height(22)
                            .objectFit(ImageFit.Contain)
                        }
                      }
                      .width(46)
                      .height(46)
                      .borderRadius(23)
                      .border({
                        width: this.isBrandSelectedForPicker(brand.key) ? 2 : 0,
                        color: '#0A59F7'
                      })

                      Text(brand.name)
                        .fontSize(11)
                        .fontColor(this.isBrandSelectedForPicker(brand.key) ? '#0A59F7' : '#475467')
                        .fontWeight(this.isBrandSelectedForPicker(brand.key) ? FontWeight.Medium : FontWeight.Normal)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                        .textAlign(TextAlign.Center)
                    }
                    .width('100%')
                    .padding({ top: 6, bottom: 6, left: 2, right: 2 })
                    .onClick(() => {
                      this.handleSelectIcon(brand.key);
                    })
                  }
                },
                (brand: BrandIconMeta) => brand.key
              )
            }
            .columnsTemplate('1fr 1fr 1fr 1fr')
            .rowsGap(6)
            .columnsGap(6)
            .width('100%')
            .layoutWeight(1)
            .scrollBar(BarState.Off)
          }
          .width('100%')
          .height('70%')
          .padding({ left: 16, right: 16, top: 16, bottom: 16 })
          .backgroundColor('#FFFFFF')
          .borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
      }
    }
    .width('100%')
    .height('100%')
  }
}
