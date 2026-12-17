interface WidgetItem2x4 {
  id: string;
  issuer: string;
  accountName: string;
  formattedCode: string;
  rawCode: string;
  type: string;
  expiresAtText: string;
  period: number;
}

const storage2x4: LocalStorage = new LocalStorage();

@Entry(storage2x4)
@Component
struct WidgetCard2x4 {
  @LocalStorageProp('itemsJson') itemsJson: string = '[]';
  @LocalStorageProp('updatedAtText') updatedAtText: string = '--:--:--';
  @LocalStorageProp('hasAccounts') hasAccounts: boolean = false;

  private getItems(): WidgetItem2x4[] {
    try {
      const parsed: WidgetItem2x4[] = JSON.parse(this.itemsJson) as WidgetItem2x4[];
      return Array.isArray(parsed) ? parsed.slice(0, 2) : [];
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
        Row({ space: 6 }) {
          Text('极简MFA')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#182431')
          Text(`更新 ${this.updatedAtText}`)
            .fontSize(10)
            .fontColor('#8C95A6')
        }
        .layoutWeight(1)
        .onClick(() => {
          this.openMainApp();
        })

        Button('刷新')
          .type(ButtonType.Normal)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#0A59F7')
          .borderRadius(10)
          .height(22)
          .padding({ left: 8, right: 8 })
          .onClick(() => {
            this.triggerRefresh();
          })
      }
      .width('100%')
      .margin({ bottom: 8 })

      // Token List (up to 2 accounts side-by-side or stacked cleanly)
      if (this.getItems().length === 0) {
        Column({ space: 6 }) {
          Text('还没有 MFA 密钥，点击打开元服务添加')
            .fontSize(12)
            .fontColor('#667085')
            .textAlign(TextAlign.Center)

          Button('打开 极简MFA')
            .type(ButtonType.Capsule)
            .fontSize(11)
            .fontColor('#0A59F7')
            .backgroundColor('#E8F0FE')
            .height(28)
            .padding({ left: 14, right: 14 })
            .onClick(() => {
              this.openMainApp();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Row({ space: 8 }) {
          ForEach(
            this.getItems(),
            (item: WidgetItem2x4) => {
              Column({ space: 4 }) {
                Text(item.issuer)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#182431')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')

                Text(item.accountName)
                  .fontSize(10)
                  .fontColor('#667085')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')

                Blank()

                Text(item.formattedCode)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .letterSpacing(1)
                  .fontColor('#0A59F7')
                  .maxLines(1)
                  .width('100%')

                Text(item.expiresAtText)
                  .fontSize(9)
                  .fontColor('#8C95A6')
                  .maxLines(1)
                  .width('100%')
              }
              .layoutWeight(1)
              .height('100%')
              .padding(10)
              .backgroundColor('#F5F8FF')
              .borderRadius(12)
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.openMainApp();
              })
            },
            (item: WidgetItem2x4) => `${item.id}_${item.rawCode}_${item.expiresAtText}`
          )
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
  }
}
