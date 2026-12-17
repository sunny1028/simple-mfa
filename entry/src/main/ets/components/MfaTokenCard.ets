import { MfaAccount, OtpCodeSnapshot } from '../model/MfaModels';
import { generateOtpSnapshot } from '../core/OtpEngine';
import { BrandIconMeta, resolveAccountBrandIcon } from '../core/BrandIconCatalog';
import { getBrandIconResource } from './BrandIconResources';

const AVATAR_COLORS: string[] = [
  '#0A59F7',
  '#007D79',
  '#6E40C9',
  '#D97706',
  '#DC2626',
  '#2563EB',
  '#059669',
  '#9333EA'
];

function pickAvatarColor(seed: string): string {
  let hash: number = 0;
  for (let i = 0; i < seed.length; i++) {
    hash = ((hash << 5) - hash + seed.charCodeAt(i)) | 0;
  }
  const index: number = Math.abs(hash) % AVATAR_COLORS.length;
  return AVATAR_COLORS[index];
}

function getInitialChar(issuer: string, accountName: string): string {
  const source: string = issuer.trim().length > 0 ? issuer.trim() : accountName.trim();
  if (source.length === 0) {
    return 'M';
  }
  return source.charAt(0).toUpperCase();
}

const DEFAULT_ACCOUNT: MfaAccount = {
  id: '',
  issuer: '',
  accountName: '',
  secret: '',
  type: 'totp',
  algorithm: 'SHA1',
  digits: 6,
  period: 30,
  counter: 0,
  note: '',
  createdAt: 0,
  updatedAt: 0
};

@Component
export struct MfaTokenCard {
  @Prop account: MfaAccount = DEFAULT_ACCOUNT;
  @Prop nowMs: number = 0;
  onCopyCode: (code: string, issuer: string) => void = () => {};
  onIncrementHotp: (accountId: string) => void = () => {};
  onDelete: (account: MfaAccount) => void = () => {};
  onIconClick: (account: MfaAccount) => void = () => {};

  private computeSnapshot(): OtpCodeSnapshot {
    try {
      return generateOtpSnapshot(this.account, this.nowMs > 0 ? this.nowMs : Date.now());
    } catch (_err) {
      return {
        code: '',
        formattedCode: '--- ---',
        remainingSeconds: 0,
        period: this.account.period,
        expiresAtMs: 0,
        expiresAtText: '密钥异常'
      };
    }
  }

  private hasDistinctAccountName(): boolean {
    const acc: string = this.account.accountName.trim();
    const iss: string = this.account.issuer.trim();
    return acc.length > 0 && acc !== iss;
  }

  private resolveBrand(): BrandIconMeta | null {
    return resolveAccountBrandIcon(this.account.issuer, this.account.accountName, this.account.iconKey);
  }

  private getResolvedIconResource(): Resource | null {
    const brand: BrandIconMeta | null = this.resolveBrand();
    if (brand === null) {
      return null;
    }
    return getBrandIconResource(brand.key);
  }

  private getAvatarBackgroundColor(): string {
    const brand: BrandIconMeta | null = this.resolveBrand();
    if (brand !== null) {
      return brand.color;
    }
    return pickAvatarColor(this.account.issuer + this.account.accountName);
  }

  build() {
    Row() {
      // Tappable brand icon / fallback letter avatar (tap opens icon picker)
      Stack() {
        Circle()
          .width(34)
          .height(34)
          .fill(this.getAvatarBackgroundColor())

        if (this.getResolvedIconResource() !== null) {
          Image(this.getResolvedIconResource() as Resource)
            .width(18)
            .height(18)
            .objectFit(ImageFit.Contain)
        } else {
          Text(getInitialChar(this.account.issuer, this.account.accountName))
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
      }
      .width(36)
      .height(36)
      .margin({ right: 8 })
      .onClick(() => {
        this.onIconClick(this.account);
      })

      // Main tappable content area (tap copies OTP code)
      Row() {
        Column() {
          Text(this.account.issuer)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#182431')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          if (this.hasDistinctAccountName()) {
            Text(this.account.accountName)
              .fontSize(11)
              .fontColor('#667085')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 1 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .margin({ right: 8 })

        // Code + countdown indicator on the same single row
        Row({ space: 8 }) {
          Text(this.computeSnapshot().formattedCode)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(
              this.account.type === 'totp' && this.computeSnapshot().remainingSeconds <= 5
                ? '#E84026'
                : '#0A59F7'
            )

          if (this.account.type === 'totp') {
            Stack() {
              Progress({
                value: this.computeSnapshot().remainingSeconds,
                total: this.account.period > 0 ? this.account.period : 30,
                type: ProgressType.Ring
              })
                .width(28)
                .height(28)
                .color(this.computeSnapshot().remainingSeconds <= 5 ? '#E84026' : '#0A59F7')
                .backgroundColor('#E5EAF2')
                .style({ strokeWidth: 2.5 })

              Text(`${this.computeSnapshot().remainingSeconds}`)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.computeSnapshot().remainingSeconds <= 5 ? '#E84026' : '#475467')
            }
          } else {
            Button('+1')
              .type(ButtonType.Capsule)
              .fontSize(11)
              .fontColor('#FFFFFF')
              .backgroundColor('#0A59F7')
              .height(26)
              .padding({ left: 8, right: 8 })
              .onClick(() => {
                this.onIncrementHotp(this.account.id);
              })
          }
        }
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        const snap: OtpCodeSnapshot = this.computeSnapshot();
        if (snap.code.length > 0) {
          this.onCopyCode(snap.code, this.account.issuer);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 54 })
    .padding({ left: 10, right: 12, top: 9, bottom: 9 })
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .alignItems(VerticalAlign.Center)
    .gesture(
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => {
          this.onDelete(this.account);
        })
    )
  }
}
