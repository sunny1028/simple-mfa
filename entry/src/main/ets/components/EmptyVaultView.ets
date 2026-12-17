@Component
export struct EmptyVaultView {
  onScanClick: () => void = () => {};
  onManualAddClick: () => void = () => {};
  onRestoreClick: () => void = () => {};

  build() {
    Column() {
      Stack() {
        Circle()
          .width(72)
          .height(72)
          .fill('#E8F0FE')
        Text('MFA')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0A59F7')
      }
      .margin({ bottom: 16 })

      Text('还没有任何 MFA 密钥')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#182431')

      Text('支持扫码添加、手动录入，或从加密备份 / 标准备份文件一键恢复；数据使用鸿蒙 HUKS 硬件级加密保存在本机。')
        .fontSize(13)
        .fontColor('#667085')
        .textAlign(TextAlign.Center)
        .lineHeight(20)
        .margin({ top: 8, bottom: 24, left: 16, right: 16 })

      Button('扫描二维码添加')
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#0A59F7')
        .fontColor('#FFFFFF')
        .borderRadius(22)
        .onClick(() => {
          this.onScanClick();
        })

      Row({ space: 12 }) {
        Button('手动输入密钥')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .fontColor('#0A59F7')
          .border({ width: 1, color: '#0A59F7' })
          .borderRadius(21)
          .onClick(() => {
            this.onManualAddClick();
          })

        Button('从备份恢复')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .fontColor('#182431')
          .border({ width: 1, color: '#D0D5DD' })
          .borderRadius(21)
          .onClick(() => {
            this.onRestoreClick();
          })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding({ top: 48, bottom: 32, left: 20, right: 20 })
    .alignItems(HorizontalAlign.Center)
  }
}
