import { curves } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppStrings, getStrings } from '../i18n/Strings';
import { formatBytes, IncomingFileInfo, IncomingRequest, TransferProgressState, WebShareState } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_ACTIVE_TAB,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_ERROR_MSG,
  STORAGE_INCOMING_REQ,
  STORAGE_LANGUAGE,
  STORAGE_TOP_SAFE_AREA,
  STORAGE_TRANSFER_PROGRESS,
  STORAGE_WEB_SHARE_STATE
} from '../service/LocalSendEngine';
import { ReceiveTab } from './ReceiveTab';
import { SendTab } from './SendTab';
import { SettingsTab } from './SettingsTab';

@Entry
@Component
struct Index {
  @StorageLink(STORAGE_ACTIVE_TAB) @Watch('onActiveTabStorageChanged') currentIndex: number = 0;
  @StorageProp(STORAGE_TOP_SAFE_AREA) topSafeArea: number = 0;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;
  @StorageProp(STORAGE_LANGUAGE) language: string = 'system';
  @State showIncomingSheet: boolean = false;
  @State showWebShareSheet: boolean = false;
  @State selectedIncomingIds: string[] = [];

  private s(): AppStrings {
    return getStrings(this.language);
  }
  private displayedTabIndex: number = 0;
  @StorageProp(STORAGE_INCOMING_REQ) @Watch('onIncomingChanged') incomingRequest: IncomingRequest | null = null;
  @StorageProp(STORAGE_WEB_SHARE_STATE) @Watch('onWebShareChanged') webShare: WebShareState = {
    active: false,
    mode: 'disabled',
    url: '',
    fileCount: 0
  };
  @StorageProp(STORAGE_TRANSFER_PROGRESS) transferProgress: TransferProgressState = {
    active: false,
    direction: 'receive',
    peerAlias: '',
    currentFileName: '',
    completedFiles: 0,
    totalFiles: 0,
    progress: 0,
    speedText: '',
    statusMessage: ''
  };
  @StorageProp(STORAGE_ERROR_MSG) errorMsg: string = '';

  private tabsController: TabsController = new TabsController();
  private tabsMounted: boolean = false;

  onActiveTabStorageChanged(): void {
    // Sync TabsController when external events (like System Share Kit) switch STORAGE_ACTIVE_TAB
    if (this.tabsMounted && this.currentIndex !== this.displayedTabIndex) {
      this.displayedTabIndex = this.currentIndex;
      try {
        this.tabsController.changeIndex(this.currentIndex);
      } catch (_err) {
        // ignore if controller not ready
      }
    }
  }

  onIncomingChanged(): void {
    this.showIncomingSheet = this.incomingRequest !== null;
    if (this.incomingRequest !== null) {
      this.selectedIncomingIds = this.incomingRequest.files.map((f: IncomingFileInfo) => f.id);
    } else {
      this.selectedIncomingIds = [];
    }
  }

  onWebShareChanged(): void {
    this.showWebShareSheet = this.webShare.active;
  }

  private toggleIncomingFile(fileId: string, checked: boolean): void {
    if (checked) {
      if (!this.selectedIncomingIds.includes(fileId)) {
        this.selectedIncomingIds = [...this.selectedIncomingIds, fileId];
      }
    } else {
      this.selectedIncomingIds = this.selectedIncomingIds.filter((id: string) => id !== fileId);
    }
  }

  private copyWebUrl(): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.webShare.url);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.getUIContext().getPromptAction().showToast({ message: '链接已复制' });
    } catch (_err) {
      // ignore
    }
  }

  private switchTab(index: number): void {
    if (this.currentIndex === index) {
      return;
    }
    if (this.tabsMounted) {
      try {
        this.tabsController.changeIndex(index);
      } catch (_err) {
        this.currentIndex = index;
      }
    } else {
      this.currentIndex = index;
    }
  }

  @Builder
  glassTabItem(title: string, icon: Resource, activeIcon: Resource, index: number) {
    Column({ space: 2 }) {
      SymbolGlyph(this.currentIndex === index ? activeIcon : icon)
        .fontSize(22)
        .fontWeight(this.currentIndex === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor([this.currentIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary')])
        .scale({
          x: this.currentIndex === index ? 1.08 : 1.0,
          y: this.currentIndex === index ? 1.08 : 1.0
        })
        .animation({
          curve: curves.springMotion(0.35, 0.72),
          expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
        })
      Text(title)
        .fontSize(10)
        .fontWeight(this.currentIndex === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
    }
    .layoutWeight(1)
    .height(50)
    .borderRadius(25)
    .backgroundColor(this.currentIndex === index ? $r('sys.color.comp_background_tertiary') : Color.Transparent)
    .justifyContent(FlexAlign.Center)
    .animation({
      curve: curves.springMotion(0.35, 0.8),
      expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
    })
    .onClick(() => this.switchTab(index))
  }

  @Builder
  webShareSheet() {
    Column({ space: 16 }) {
      Text(
        this.webShare.mode === 'download'
          ? `对方无需安装 LocalSend，同一 Wi-Fi 下扫码或浏览器打开下方链接即可下载 ${this.webShare.fileCount} 个文件`
          : '对方无需安装 LocalSend，同一 Wi-Fi 下扫码或浏览器打开下方链接即可向本机上传文件'
      )
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
        .width('100%')

      Column() {
        QRCode(this.webShare.url)
          .width(180)
          .height(180)
          .color('#000000')
          .backgroundColor('#FFFFFF')
      }
      .padding(16)
      .backgroundColor('#FFFFFF')
      .borderRadius(20)
      .shadow(ShadowStyle.OUTER_DEFAULT_SM)

      Text(this.webShare.url)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.brand'))
        .onClick(() => this.copyWebUrl())

      Row({ space: 12 }) {
        Button('复制链接', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_primary'))
          .onClick(() => this.copyWebUrl())

        Button('停止分享', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .backgroundColor($r('sys.color.warning'))
          .fontColor('#FFFFFF')
          .onClick(() => {
            this.showWebShareSheet = false;
            LocalSendEngine.getInstance().stopWebShare();
          })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 20, right: 20, top: 6, bottom: 28 })
  }

  @Builder
  incomingRequestSheet() {
    Column({ space: 16 }) {
      if (this.incomingRequest !== null) {
        Text(`来自 ${this.incomingRequest.senderAlias} (${this.incomingRequest.ip}) · 已选 ${this.selectedIncomingIds.length}/${this.incomingRequest.files.length} 个文件`)
          .fontSize(14)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')

        Scroll() {
          Column() {
            ForEach(this.incomingRequest.files, (f: IncomingFileInfo, index: number) => {
              Row({ space: 10 }) {
                Checkbox()
                  .select(this.selectedIncomingIds.includes(f.id))
                  .selectedColor($r('sys.color.brand'))
                  .width(20)
                  .height(20)
                  .onChange((checked: boolean) => {
                    this.toggleIncomingFile(f.id, checked);
                  })
                Text(f.fileName)
                  .fontSize(14)
                  .fontColor($r('sys.color.font_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(formatBytes(f.size))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })

              if (this.incomingRequest && index < this.incomingRequest.files.length - 1) {
                Divider()
                  .color($r('sys.color.comp_divider'))
                  .margin({ left: 44, right: 14 })
              }
            }, (f: IncomingFileInfo) => f.id)
          }
          .width('100%')
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(16)
        }
        .constraintSize({ maxHeight: 220 })

        Row({ space: 12 }) {
          Button('拒绝', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(44)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .fontColor($r('sys.color.font_primary'))
            .onClick(() => {
              if (this.incomingRequest) {
                LocalSendEngine.getInstance().declineIncomingRequest(this.incomingRequest.sessionId);
              }
              this.showIncomingSheet = false;
            })

          Button(`接收 (${this.selectedIncomingIds.length})`, { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(44)
            .backgroundColor($r('sys.color.brand'))
            .fontColor('#FFFFFF')
            .enabled(this.selectedIncomingIds.length > 0)
            .onClick(() => {
              if (this.incomingRequest) {
                LocalSendEngine.getInstance().acceptIncomingRequest(
                  this.incomingRequest,
                  [...this.selectedIncomingIds]
                );
              }
              this.showIncomingSheet = false;
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Main full-bleed content area
      Column() {
        // Floating native-style error notification capsule
        if (this.errorMsg.length > 0) {
          Row({ space: 10 }) {
            Text(this.errorMsg)
              .fontSize(13)
              .fontColor($r('sys.color.warning'))
              .maxLines(3)
              .layoutWeight(1)
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(14)
                .fontColor([$r('sys.color.warning')])
            }
            .width(26)
            .height(26)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .onClick(() => {
              AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, '');
            })
          }
          .width('calc(100% - 32vp)')
          .margin({ top: this.topSafeArea + 8, bottom: 4 })
          .padding({ left: 16, right: 12, top: 10, bottom: 10 })
          .borderRadius(18)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_SM)
          .transition(
            TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ y: -16 }))
              .animation({ duration: 260, curve: Curve.FastOutSlowIn })
          )
        }

        // Floating native-style transfer progress capsule
        if (this.transferProgress.active) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text(`${this.transferProgress.statusMessage} (${this.transferProgress.completedFiles}/${this.transferProgress.totalFiles})`)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (this.transferProgress.speedText.length > 0) {
                Text(this.transferProgress.speedText)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              Text(`${this.transferProgress.progress}%`)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.brand'))
              if (this.transferProgress.direction === 'send') {
                Text('取消')
                  .fontSize(13)
                  .fontColor($r('sys.color.warning'))
                  .onClick(() => {
                    LocalSendEngine.getInstance().cancelCurrentSend();
                  })
              }
            }
            .width('100%')

            Progress({ value: this.transferProgress.progress, total: 100, type: ProgressType.Linear })
              .color($r('sys.color.brand'))
              .width('100%')
          }
          .width('calc(100% - 32vp)')
          .margin({ top: this.errorMsg.length > 0 ? 4 : this.topSafeArea + 8, bottom: 4 })
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .borderRadius(18)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_SM)
          .transition(
            TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ y: -16 }))
              .animation({ duration: 260, curve: Curve.FastOutSlowIn })
          )
        }

        Tabs({ barPosition: BarPosition.End, index: 0, controller: this.tabsController }) {
          TabContent() {
            Column() {
              ReceiveTab()
            }
            .width('100%')
            .height('100%')
            .opacity(this.currentIndex === 0 ? 1.0 : 0.55)
            .scale({
              x: this.currentIndex === 0 ? 1.0 : 0.96,
              y: this.currentIndex === 0 ? 1.0 : 0.96
            })
            .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            .transition(
              TransitionEffect.OPACITY
                .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
                .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            )
          }

          TabContent() {
            Column() {
              SendTab()
            }
            .width('100%')
            .height('100%')
            .opacity(this.currentIndex === 1 ? 1.0 : 0.55)
            .scale({
              x: this.currentIndex === 1 ? 1.0 : 0.96,
              y: this.currentIndex === 1 ? 1.0 : 0.96
            })
            .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            .transition(
              TransitionEffect.OPACITY
                .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
                .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            )
          }

          TabContent() {
            Column() {
              SettingsTab()
            }
            .width('100%')
            .height('100%')
            .opacity(this.currentIndex === 2 ? 1.0 : 0.55)
            .scale({
              x: this.currentIndex === 2 ? 1.0 : 0.96,
              y: this.currentIndex === 2 ? 1.0 : 0.96
            })
            .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            .transition(
              TransitionEffect.OPACITY
                .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
                .animation({
              curve: curves.springMotion(0.36, 0.84),
              expectedFrameRateRange: { expected: 120, min: 60, max: 120 }
            })
            )
          }
        }
        .layoutWeight(1)
        .barHeight(0)
        .scrollable(true)
        .animationDuration(320)
        .onAppear(() => {
          this.tabsMounted = true;
          try {
            this.tabsController.preloadItems([0, 1, 2]).catch(() => {});
            if (this.currentIndex !== this.displayedTabIndex) {
              this.displayedTabIndex = this.currentIndex;
              this.tabsController.changeIndex(this.currentIndex);
            }
          } catch (_err) {
            // ignore
          }
        })
        .onAnimationStart((_index: number, targetIndex: number) => {
          this.displayedTabIndex = targetIndex;
          this.currentIndex = targetIndex;
        })
        .onChange((idx: number) => {
          this.displayedTabIndex = idx;
          this.currentIndex = idx;
        })
      }
      .width('100%')
      .height('100%')

      // Floating Luminous Glass Capsule Navigation Bar
      Row({ space: 4 }) {
        this.glassTabItem(
          this.s().tabReceive,
          $r('sys.symbol.arrow_down_circle'),
          $r('sys.symbol.arrow_down_circle'),
          0
        )
        this.glassTabItem(
          this.s().tabSend,
          $r('sys.symbol.paperplane'),
          $r('sys.symbol.paperplane_fill'),
          1
        )
        this.glassTabItem(
          this.s().tabSettings,
          $r('sys.symbol.gearshape'),
          $r('sys.symbol.gearshape_fill'),
          2
        )
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .height(60)
      .padding(5)
      .borderRadius(30)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.AVERAGE,
        scale: 1.0
      })
      .border({
        width: 0.8,
        color: $r('sys.color.comp_divider')
      })
      .shadow(ShadowStyle.OUTER_DEFAULT_MD)
      .margin({ bottom: Math.max(this.bottomSafeArea, 12) + 6 })

      // Dedicated zero-size host for Web Share sheet so dismissing never disturbs the glass tab bar
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showWebShareSheet, this.webShareSheet(), {
          title: { title: this.webShare.mode === 'download' ? '通过链接分享' : '通过浏览器接收' },
          showClose: true,
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true,
          blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
          backgroundColor: Color.Transparent,
          onDisappear: () => {
            if (this.webShare.active) {
              LocalSendEngine.getInstance().stopWebShare();
            }
          }
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
    .bindSheet($$this.showIncomingSheet, this.incomingRequestSheet(), {
      title: { title: '收到传输请求' },
      showClose: true,
      detents: [SheetSize.FIT_CONTENT],
      dragBar: true,
      blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
      backgroundColor: Color.Transparent,
      onDisappear: () => {
        if (this.incomingRequest) {
          LocalSendEngine.getInstance().declineIncomingRequest(this.incomingRequest.sessionId);
        }
      }
    })
  }
}
