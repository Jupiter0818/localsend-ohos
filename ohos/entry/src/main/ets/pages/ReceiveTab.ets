import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppSettings, formatBytes, ReceivedRecord } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_LOCAL_IPS,
  STORAGE_RECEIVED_LIST,
  STORAGE_SERVER_RUNNING,
  STORAGE_SETTINGS
} from '../service/LocalSendEngine';

@Component
export struct ReceiveTab {
  @StorageProp(STORAGE_SETTINGS) settings: AppSettings = {
    alias: 'HarmonyOS',
    port: 53317,
    https: true,
    quickSave: false,
    themeMode: 'system',
    pin: ''
  };
  @StorageProp(STORAGE_SERVER_RUNNING) serverRunning: boolean = false;
  @StorageProp(STORAGE_LOCAL_IPS) localIps: string[] = [];
  @StorageProp(STORAGE_RECEIVED_LIST) receivedList: ReceivedRecord[] = [];
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message });
    } catch (_err) {
      // ignore
    }
  }

  private copyText(content: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, content);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.showToast('已复制到剪贴板');
    } catch (_err) {
      this.showToast('复制失败');
    }
  }

  private async exportFile(record: ReceivedRecord): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const ok = await LocalSendEngine.getInstance().exportReceivedFile(context, record);
    if (ok) {
      this.showToast(`已保存 ${record.fileName} 到文件管理`);
    }
  }

  private confirmClearHistory(): void {
    this.getUIContext().showAlertDialog({
      title: '清空接收记录',
      message: '仅清空列表记录，不会删除已保存到文件管理的文件。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '清空',
        fontColor: $r('sys.color.warning'),
        action: () => {
          LocalSendEngine.getInstance().clearReceivedHistory();
        }
      }
    });
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        // Native HarmonyOS Large Title Header
        Row() {
          Text('接收')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
          Blank()
          // Status capsule badge
          Row({ space: 6 }) {
            Circle({ width: 7, height: 7 })
              .fill(this.serverRunning ? '#00B42A' : $r('sys.color.warning'))
            Text(this.serverRunning ? '等待接收' : '未运行')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.serverRunning ? '#00B42A' : $r('sys.color.warning'))
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(999)
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 8, bottom: 4 })

        // Device Identity Hero Card (HarmonyOS Share style)
        Column({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Circle({ width: 92, height: 92 })
              .fill($r('sys.color.comp_background_tertiary'))
              .opacity(0.6)
            Circle({ width: 72, height: 72 })
              .fill($r('sys.color.comp_background_tertiary'))
            Image($r('app.media.icon'))
              .width(52)
              .height(52)
              .borderRadius(14)
          }

          Column({ space: 4 }) {
            Text(this.settings.alias)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))

            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.wifi'))
                .fontSize(14)
                .fontColor([$r('sys.color.font_secondary')])
              Text(
                this.localIps.length > 0
                  ? `${this.localIps.join(' · ')} : ${this.settings.port}`
                  : `端口 ${this.settings.port}（未检测到局域网 IP）`
              )
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
            }
          }
          .alignItems(HorizontalAlign.Center)

          // Protocol & security pills
          Row({ space: 8 }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.lock_shield'))
                .fontSize(13)
                .fontColor([$r('sys.color.brand')])
              Text(this.settings.https ? 'HTTPS 加密' : 'HTTP 明文')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
            }
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(999)

            if (this.settings.pin && this.settings.pin.trim().length > 0) {
              Row({ space: 4 }) {
                Text('PIN 保护')
                  .fontSize(12)
                  .fontColor($r('sys.color.brand'))
              }
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(999)
            } else {
              Row({ space: 4 }) {
                Text('协议 v2.2')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(999)
            }
          }

          if (!this.serverRunning) {
            Button('重试启动服务', { type: ButtonType.Capsule })
              .height(38)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .backgroundColor($r('sys.color.brand'))
              .fontColor('#FFFFFF')
              .padding({ left: 20, right: 20 })
              .onClick(() => {
                LocalSendEngine.getInstance().startServices();
              })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 24, bottom: 24 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(24)
        .alignItems(HorizontalAlign.Center)

        // Quick Save Card
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('快速保存')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('自动接收局域网发来的文件，免确认')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: this.settings.quickSave })
            .selectedColor($r('sys.color.brand'))
            .onChange((isOn: boolean) => {
              LocalSendEngine.getInstance().updateSettings(
                {
                  alias: this.settings.alias,
                  port: this.settings.port,
                  https: this.settings.https,
                  quickSave: isOn,
                  themeMode: this.settings.themeMode,
                  pin: this.settings.pin
                },
                false
              );
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(20)

        // Received History Section
        Column({ space: 10 }) {
          Row() {
            Text(`最近接收 (${this.receivedList.length})`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_secondary'))
            Blank()
            if (this.receivedList.length > 0) {
              Text('清空')
                .fontSize(13)
                .fontColor($r('sys.color.warning'))
                .onClick(() => this.confirmClearHistory())
            }
          }
          .width('100%')
          .padding({ left: 8, right: 8 })

          if (this.receivedList.length === 0) {
            Column({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.arrow_down_circle'))
                .fontSize(32)
                .fontColor([$r('sys.color.font_tertiary')])
              Text('暂无接收记录')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
              Text('其他设备连接同一 Wi-Fi 后即可向本机发送文件')
                .fontSize(12)
                .fontColor($r('sys.color.font_tertiary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding({ top: 32, bottom: 32, left: 16, right: 16 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(20)
            .alignItems(HorizontalAlign.Center)
          } else {
            Column() {
              ForEach(this.receivedList, (item: ReceivedRecord, index: number) => {
                Column({ space: 8 }) {
                  Row({ space: 12 }) {
                    Column() {
                      SymbolGlyph(item.textContent ? $r('sys.symbol.message') : $r('sys.symbol.doc_text'))
                        .fontSize(20)
                        .fontColor([$r('sys.color.brand')])
                    }
                    .width(40)
                    .height(40)
                    .borderRadius(12)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .justifyContent(FlexAlign.Center)

                    Column({ space: 2 }) {
                      Text(item.fileName)
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`来自 ${item.senderAlias} · ${formatBytes(item.size)}`)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (item.textContent && item.textContent.length > 0) {
                      Button('复制', { type: ButtonType.Capsule })
                        .height(30)
                        .fontSize(12)
                        .fontColor($r('sys.color.brand'))
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .padding({ left: 12, right: 12 })
                        .onClick(() => this.copyText(item.textContent ?? ''))
                    } else {
                      Button('保存', { type: ButtonType.Capsule })
                        .height(30)
                        .fontSize(12)
                        .fontColor($r('sys.color.brand'))
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .padding({ left: 12, right: 12 })
                        .onClick(() => this.exportFile(item))
                    }
                  }
                  .width('100%')

                  if (item.textContent && item.textContent.length > 0) {
                    Text(item.textContent)
                      .fontSize(13)
                      .fontColor($r('sys.color.font_primary'))
                      .maxLines(3)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                      .padding(10)
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .borderRadius(12)
                  } else {
                    Text(item.savedPath)
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 14, bottom: 14 })

                if (index < this.receivedList.length - 1) {
                  Divider()
                    .color($r('sys.color.comp_divider'))
                    .margin({ left: 68, right: 16 })
                }
              }, (item: ReceivedRecord) => item.id)
            }
            .width('100%')
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(20)
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 88 + this.bottomSafeArea })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
