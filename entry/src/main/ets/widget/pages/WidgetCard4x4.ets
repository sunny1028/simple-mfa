interface WidgetItem4x4 {
  id: string;
  issuer: string;
  accountName: string;
  formattedCode: string;
  rawCode: string;
  type: string;
  expiresAtText: string;
  period: number;
}

const storage4x4: LocalStorage = new LocalStorage();

@Entry(storage4x4)
@Component
struct WidgetCard4x4 {
  @LocalStorageProp('itemsJson') itemsJson: string = '[]';
  @LocalStorageProp('updatedAtText') updatedAtText: string = '--:--:--';
  @LocalStorageProp('hasAccounts') hasAccounts: boolean = false;

  private getItems(): WidgetItem4x4[] {
    try {
      const parsed: WidgetItem4x4[] = JSON.parse(this.itemsJson) as WidgetItem4x4[];
      return Array.isArray(parsed) ? parsed.slice(0, 4) : [];
    } catch (_err) {
      return [];
    }
  }

  private triggerRefresh(): void {
    postCardAction(this, {
      action: 'message',
      params: {
        action: 'refresh'
      }
    });
  }

  private openMainApp(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        targetPage: 'pages/Index'
      }
    });
  }

  build() {
    Column() {
      // Card Header
      Row() {
        Column() {
          Text('极简MFA')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#182431')
          Text(`最近刷新 ${this.updatedAtText} · 点击刷新获取最新密码`)
            .fontSize(10)
            .fontColor('#8C95A6')
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => {
          this.openMainApp();
        })

        Button('刷新')
          .type(ButtonType.Normal)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#0A59F7')
          .borderRadius(12)
          .height(26)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            this.triggerRefresh();
          })
      }
      .width('100%')
      .margin({ bottom: 10 })

      // Token List (up to 4 accounts)
      if (this.getItems().length === 0) {
        Column({ space: 10 }) {
          Text('还没有任何 MFA 密钥')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#344054')

          Text('添加密钥后将自动在此展示前 4 个验证码')
            .fontSize(11)
            .fontColor('#667085')
            .textAlign(TextAlign.Center)

          Button('打开元服务添加密钥')
            .type(ButtonType.Capsule)
            .fontSize(12)
            .fontColor('#FFFFFF')
            .backgroundColor('#0A59F7')
            .height(32)
            .padding({ left: 16, right: 16 })
            .onClick(() => {
              this.openMainApp();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column({ space: 8 }) {
          ForEach(
            this.getItems(),
            (item: WidgetItem4x4) => {
              Row() {
                Column({ space: 2 }) {
                  Text(item.issuer)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#182431')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(item.accountName)
                    .fontSize(10)
                    .fontColor('#667085')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Column({ space: 2 }) {
                  Text(item.formattedCode)
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .letterSpacing(1.5)
                    .fontColor('#0A59F7')
                  Text(item.expiresAtText)
                    .fontSize(9)
                    .fontColor('#8C95A6')
                }
                .alignItems(HorizontalAlign.End)
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor('#F5F8FF')
              .borderRadius(12)
              .onClick(() => {
                this.openMainApp();
              })
            },
            (item: WidgetItem4x4) => `${item.id}_${item.rawCode}_${item.expiresAtText}`
          )
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
  }
}
