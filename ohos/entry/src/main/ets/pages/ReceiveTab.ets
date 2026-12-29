import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppStrings, getStrings } from '../i18n/Strings';
import { AppSettings, formatBytes, formatFingerprint, isMediaFile, ReceivedRecord } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_ACTIVE_TAB,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_FINGERPRINT,
  STORAGE_LANGUAGE,
  STORAGE_LOCAL_IPS,
  STORAGE_RECEIVED_LIST,
  STORAGE_SERVER_RUNNING,
  STORAGE_SETTINGS,
  STORAGE_TOP_SAFE_AREA
} from '../service/LocalSendEngine';

@Component
export struct ReceiveTab {
  @StorageProp(STORAGE_SETTINGS) settings: AppSettings = {
    alias: 'HarmonyOS',
    port: 53317,
    https: true,
    quickSave: false,
    themeMode: 'system',
    pin: '',
    language: 'system'
  };
  @StorageProp(STORAGE_SERVER_RUNNING) @Watch('onAnimationConditionChanged') serverRunning: boolean = false;
  @StorageProp(STORAGE_ACTIVE_TAB) @Watch('onAnimationConditionChanged') activeTab: number = 0;
  @StorageProp(STORAGE_LOCAL_IPS) localIps: string[] = [];
  @StorageProp(STORAGE_RECEIVED_LIST) receivedList: ReceivedRecord[] = [];
  @StorageProp(STORAGE_TOP_SAFE_AREA) topSafeArea: number = 0;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;
  @StorageProp(STORAGE_FINGERPRINT) fingerprint: string = '';
  @StorageProp(STORAGE_LANGUAGE) language: string = 'system';

  @State logoAngle: number = 0;
  @State pulseScale: number = 1.0;
  @State pulseOpacity: number = 0.28;
  @State showDeviceInfoSheet: boolean = false;
  @State showHistorySheet: boolean = false;
  private appeared: boolean = false;

  private s(): AppStrings {
    return getStrings(this.language);
  }

  private getVisualIds(): string {
    if (!this.serverRunning) {
      return this.s().notRunning;
    }
    if (this.localIps.length === 0) {
      return `:${this.settings.port}`;
    }
    const ids: string[] = [];
    for (const ip of this.localIps) {
      const parts = ip.split('.');
      const last = parts.length > 0 ? parts[parts.length - 1] : ip;
      const tag = `#${last}`;
      if (!ids.includes(tag)) {
        ids.push(tag);
      }
    }
    return ids.join(' · ');
  }

  onAnimationConditionChanged(): void {
    if (this.appeared) {
      this.syncAnimations();
    }
  }

  private syncAnimations(): void {
    const shouldAnimate = this.serverRunning && this.activeTab === 0;
    try {
      if (shouldAnimate) {
        this.pulseScale = 1.0;
        this.pulseOpacity = 0.26;
        this.getUIContext().animateTo(
          {
            duration: 2600,
            curve: Curve.EaseOut,
            iterations: -1,
            playMode: PlayMode.Normal,
            expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
          },
          () => {
            this.pulseScale = 1.72;
            this.pulseOpacity = 0.0;
          }
        );
        this.getUIContext().animateTo(
          {
            duration: 18000,
            curve: Curve.Linear,
            iterations: -1,
            playMode: PlayMode.Normal,
            expectedFrameRateRange: { expected: 60, min: 30, max: 120 }
          },
          () => {
            this.logoAngle = 360;
          }
        );
      } else {
        this.getUIContext().animateTo({ duration: 150 }, () => {
          this.pulseScale = 1.0;
          this.pulseOpacity = 0.0;
          this.logoAngle = 0;
        });
      }
    } catch (_err) {
      // ignore if UIContext not ready
    }
  }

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

  private async shareFile(record: ReceivedRecord): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await LocalSendEngine.getInstance().shareReceivedFile(context, record);
  }

  private async saveToGallery(record: ReceivedRecord): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const ok = await LocalSendEngine.getInstance().saveReceivedToGallery(context, record);
    if (ok) {
      this.showToast(`已保存 ${record.fileName} 到系统相册`);
    }
  }

  private confirmClearHistory(): void {
    this.getUIContext().showAlertDialog({
      title: '清空接收记录',
      message: '仅清空列表记录，不会删除已保存到相册或文件管理的文件。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: this.s().cancelBtn,
        action: () => {}
      },
      secondaryButton: {
        value: this.s().clearBtn,
        fontColor: $r('sys.color.warning'),
        action: () => {
          LocalSendEngine.getInstance().clearReceivedHistory();
        }
      }
    });
  }

  @Builder
  deviceInfoSheet() {
    Column({ space: 14 }) {
      Column() {
        Row() {
          Text(this.s().deviceAliasLabel)
            .fontSize(14)
            .fontColor($r('sys.color.font_secondary'))
          Blank()
          Text(this.settings.alias)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })

        Row() {
          Text(this.s().deviceModelLabel)
            .fontSize(14)
            .fontColor($r('sys.color.font_secondary'))
          Blank()
          Text(LocalSendEngine.getInstance().getDeviceModel())
            .fontSize(14)
            .fontColor($r('sys.color.font_primary'))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })

        Row() {
          Text(this.s().protocolVersionLabel)
            .fontSize(14)
            .fontColor($r('sys.color.font_secondary'))
          Blank()
          Text(`v2.2 (${this.settings.https ? 'HTTPS' : 'HTTP'} :${this.settings.port})`)
            .fontSize(14)
            .fontColor($r('sys.color.font_primary'))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })

        Column({ space: 4 }) {
          Row() {
            Text(this.s().localIpLabel)
              .fontSize(14)
              .fontColor($r('sys.color.font_secondary'))
            Blank()
            if (this.localIps.length > 0) {
              Text(this.s().copyBtn)
                .fontSize(13)
                .fontColor($r('sys.color.brand'))
                .onClick(() => this.copyText(this.localIps.join(', ')))
            }
          }
          .width('100%')
          Text(this.localIps.length > 0 ? this.localIps.join('  ·  ') : '--')
            .fontSize(13)
            .fontColor($r('sys.color.font_primary'))
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })

        Column({ space: 6 }) {
          Row() {
            Text(this.s().certFingerprintLabel)
              .fontSize(14)
              .fontColor($r('sys.color.font_secondary'))
            Blank()
            if (this.fingerprint.length > 0) {
              Text(this.s().copyBtn)
                .fontSize(13)
                .fontColor($r('sys.color.brand'))
                .onClick(() => this.copyText(this.fingerprint))
            }
          }
          .width('100%')
          Text(formatFingerprint(this.fingerprint))
            .fontSize(11)
            .fontColor($r('sys.color.font_primary'))
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      }
      .width('100%')
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .borderRadius(18)

      Button(this.s().refreshNetworkBtn, { type: ButtonType.Capsule })
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor($r('sys.color.brand'))
        .fontColor('#FFFFFF')
        .onClick(() => {
          LocalSendEngine.getInstance().refreshNearbyDevices();
          this.showToast('已刷新网卡并重新广播');
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  @Builder
  historySheet() {
    Column({ space: 12 }) {
      if (this.receivedList.length > 0) {
        Row() {
          Text(`${this.receivedList.length} 项记录`)
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
          Blank()
          Text(this.s().clearBtn)
            .fontSize(13)
            .fontColor($r('sys.color.warning'))
            .onClick(() => this.confirmClearHistory())
        }
        .width('100%')
      }

      if (this.receivedList.length === 0) {
        Column({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.arrow_down_circle'))
            .fontSize(34)
            .fontColor([$r('sys.color.font_tertiary')])
          Text(this.s().noReceivedTitle)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
          Text(this.s().noReceivedDesc)
            .fontSize(12)
            .fontColor($r('sys.color.font_tertiary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 36, bottom: 44 })
        .alignItems(HorizontalAlign.Center)
      } else {
        Scroll() {
          Column() {
            ForEach(this.receivedList, (item: ReceivedRecord, index: number) => {
              Column({ space: 8 }) {
                Row({ space: 12 }) {
                  Column() {
                    SymbolGlyph(item.textContent ? $r('sys.symbol.message') : $r('sys.symbol.doc_text'))
                      .fontSize(20)
                      .fontColor([$r('sys.color.brand')])
                  }
                  .width(38)
                  .height(38)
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
                    Text(`${this.s().fromPrefix} ${item.senderAlias} · ${formatBytes(item.size)}`)
                      .fontSize(12)
                      .fontColor($r('sys.color.font_secondary'))
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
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
                }

                Row({ space: 8 }) {
                  if (item.textContent && item.textContent.length > 0) {
                    Button(this.s().copyBtn, { type: ButtonType.Capsule })
                      .height(30)
                      .fontSize(12)
                      .fontColor($r('sys.color.brand'))
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .padding({ left: 12, right: 12 })
                      .onClick(() => this.copyText(item.textContent ?? ''))
                    Button(this.s().shareBtn, { type: ButtonType.Capsule })
                      .height(30)
                      .fontSize(12)
                      .fontColor($r('sys.color.brand'))
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .padding({ left: 12, right: 12 })
                      .onClick(() => this.shareFile(item))
                  } else {
                    if (isMediaFile(item.fileName).length > 0) {
                      Button(this.s().saveToGalleryBtn, { type: ButtonType.Capsule })
                        .height(30)
                        .fontSize(12)
                        .fontColor($r('sys.color.brand'))
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .padding({ left: 12, right: 12 })
                        .onClick(() => this.saveToGallery(item))
                    }
                    Button(this.s().shareBtn, { type: ButtonType.Capsule })
                      .height(30)
                      .fontSize(12)
                      .fontColor($r('sys.color.brand'))
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .padding({ left: 12, right: 12 })
                      .onClick(() => this.shareFile(item))
                    Button(this.s().saveBtn, { type: ButtonType.Capsule })
                      .height(30)
                      .fontSize(12)
                      .fontColor($r('sys.color.brand'))
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .padding({ left: 12, right: 12 })
                      .onClick(() => this.exportFile(item))
                  }
                }
                .width('100%')
                .justifyContent(FlexAlign.End)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })

              if (index < this.receivedList.length - 1) {
                Divider()
                  .color($r('sys.color.comp_divider'))
                  .margin({ left: 14, right: 14 })
              }
            }, (item: ReceivedRecord) => item.id)
          }
          .width('100%')
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(18)
        }
        .constraintSize({ maxHeight: 380 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Static Ambient Luminous Aura Layer (zero per-frame full-screen repaint)
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['50%', '36%'],
          radius: '75%',
          colors: [
            ['#2C0A59F7', 0.0],
            ['#1400B4AA', 0.45],
            ['#00000000', 1.0]
          ]
        })
        .renderGroup(true)

      // Main layout
      Column() {
        // Minimal Top Header Bar: Brand Pill + Glass Icon Buttons
        Row() {
          Row({ space: 6 }) {
            Text('LocalSend')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
            Text('v2.2')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(999)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
              .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          }

          Blank()

          Row({ space: 10 }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.doc_text'))
                  .fontSize(19)
                  .fontColor([$r('sys.color.font_primary')])
              }
              .width(42)
              .height(42)
              .backgroundColor(Color.Transparent)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, {
                colorMode: ThemeColorMode.SYSTEM,
                adaptiveColor: AdaptiveColor.DEFAULT
              })
              .border({ width: 0.7, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_XS)
              .onClick(() => {
                this.showHistorySheet = true;
              })

              if (this.receivedList.length > 0) {
                Circle({ width: 9, height: 9 })
                  .fill($r('sys.color.brand'))
                  .margin({ top: 3, right: 3 })
              }
            }

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.lock_shield'))
                .fontSize(19)
                .fontColor([$r('sys.color.font_primary')])
            }
            .width(42)
            .height(42)
            .backgroundColor(Color.Transparent)
            .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, {
              colorMode: ThemeColorMode.SYSTEM,
              adaptiveColor: AdaptiveColor.DEFAULT
            })
            .border({ width: 0.7, color: $r('sys.color.comp_divider') })
            .shadow(ShadowStyle.OUTER_DEFAULT_XS)
            .onClick(() => {
              LocalSendEngine.getInstance().refreshLocalIps();
              this.showDeviceInfoSheet = true;
            })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: this.topSafeArea + 12 })

        // Centerpiece: Optical Glass Orb + Rotating Emblem + Bold Alias + Glass Status Pill
        Column({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.serverRunning) {
              Circle({ width: 120, height: 120 })
                .fill($r('sys.color.brand'))
                .opacity(this.pulseOpacity)
                .scale({ x: this.pulseScale, y: this.pulseScale })
            }

            // Outer translucent optical glass ring
            Column()
              .width(136)
              .height(136)
              .borderRadius(68)
              .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, {
                colorMode: ThemeColorMode.SYSTEM,
                adaptiveColor: AdaptiveColor.AVERAGE
              })
              .border({ width: 1, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_MD)

            // Inner soft glass core + rotating LocalSend emblem
            Column() {
              Image($r('app.media.icon'))
                .width(78)
                .height(78)
                .borderRadius(20)
                .rotate({ angle: this.logoAngle })
            }
            .width(106)
            .height(106)
            .borderRadius(53)
            .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
            .justifyContent(FlexAlign.Center)
          }
          .width(184)
          .height(184)
          .onClick(() => {
            LocalSendEngine.getInstance().refreshLocalIps();
            this.showDeviceInfoSheet = true;
          })

          Text(this.settings.alias)
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 24, right: 24 })

          // Frosted Glass Identity & Status Pill
          Row({ space: 8 }) {
            Circle({ width: 8, height: 8 })
              .fill(this.serverRunning ? '#00B42A' : $r('sys.color.warning'))
            Text(this.getVisualIds())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('·')
              .fontSize(15)
              .fontColor($r('sys.color.font_tertiary'))
            Text(this.settings.https ? 'TLS' : 'HTTP')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.brand'))
            if (this.settings.pin && this.settings.pin.trim().length > 0) {
              SymbolGlyph($r('sys.symbol.lock_shield'))
                .fontSize(14)
                .fontColor([$r('sys.color.brand')])
            }
          }
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .borderRadius(999)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, {
            colorMode: ThemeColorMode.SYSTEM,
            adaptiveColor: AdaptiveColor.DEFAULT
          })
          .border({ width: 0.7, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_XS)
          .onClick(() => {
            LocalSendEngine.getInstance().refreshLocalIps();
            this.showDeviceInfoSheet = true;
          })

          if (!this.serverRunning) {
            Button(this.s().retryStart, { type: ButtonType.Capsule })
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .backgroundColor($r('sys.color.brand'))
              .fontColor('#FFFFFF')
              .padding({ left: 24, right: 24 })
              .margin({ top: 4 })
              .onClick(() => {
                LocalSendEngine.getInstance().startServices();
              })
          }
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // Unified Frosted Glass Control Dock (Browser Receive | Quick Save)
        Row({ space: 0 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.wifi'))
              .fontSize(16)
              .fontColor([$r('sys.color.brand')])
            Text(this.s().webReceiveTitle)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
          }
          .layoutWeight(1)
          .height(48)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            LocalSendEngine.getInstance().startWebUploadShare();
          })

          Divider()
            .vertical(true)
            .height(22)
            .color($r('sys.color.comp_divider'))

          Row({ space: 8 }) {
            Text(this.s().quickSave)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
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
                    pin: this.settings.pin,
                    language: this.settings.language
                  },
                  false
                );
              })
          }
          .layoutWeight(1)
          .height(48)
          .justifyContent(FlexAlign.Center)
        }
        .width('86%')
        .constraintSize({ maxWidth: 340 })
        .height(52)
        .borderRadius(26)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
          colorMode: ThemeColorMode.SYSTEM,
          adaptiveColor: AdaptiveColor.DEFAULT
        })
        .border({ width: 0.8, color: $r('sys.color.comp_divider') })
        .shadow(ShadowStyle.OUTER_DEFAULT_SM)
        .margin({ bottom: Math.max(this.bottomSafeArea, 12) + 82 })
      }
      .width('100%')
      .height('100%')

      // Dedicated zero-size sheet hosts
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showDeviceInfoSheet, this.deviceInfoSheet(), {
          title: { title: this.s().deviceInfoTitle },
          showClose: true,
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true,
          blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
          backgroundColor: Color.Transparent
        })

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showHistorySheet, this.historySheet(), {
          title: { title: this.s().recentReceived },
          showClose: true,
          detents: [SheetSize.MEDIUM, SheetSize.LARGE],
          dragBar: true,
          blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
          backgroundColor: Color.Transparent
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
    .onAppear(() => {
      this.appeared = true;
      this.syncAnimations();
    })
  }
}
