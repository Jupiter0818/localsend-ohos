import { formatBytes, IncomingFileInfo, IncomingRequest, TransferProgressState } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_ACTIVE_TAB,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_ERROR_MSG,
  STORAGE_INCOMING_REQ,
  STORAGE_TOP_SAFE_AREA,
  STORAGE_TRANSFER_PROGRESS
} from '../service/LocalSendEngine';
import { ReceiveTab } from './ReceiveTab';
import { SendTab } from './SendTab';
import { SettingsTab } from './SettingsTab';

class IncomingFileSource implements IDataSource {
  private files: IncomingFileInfo[] = [];
  private listeners: Set<DataChangeListener> = new Set<DataChangeListener>();

  totalCount(): number {
    return this.files.length;
  }

  getData(index: number): IncomingFileInfo {
    return this.files[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.add(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners.delete(listener);
  }

  setFiles(files: IncomingFileInfo[]): void {
    this.files = files;
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }
}

@Entry
@Component
struct Index {
  @StorageLink(STORAGE_ACTIVE_TAB) currentIndex: number = 0;
  @StorageProp(STORAGE_TOP_SAFE_AREA) topSafeArea: number = 0;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;
  @State showIncomingSheet: boolean = false;
  @StorageProp(STORAGE_INCOMING_REQ) @Watch('onIncomingChanged') incomingRequest: IncomingRequest | null = null;
  @StorageProp(STORAGE_TRANSFER_PROGRESS) transferProgress: TransferProgressState = {
    active: false,
    direction: 'receive',
    peerAlias: '',
    currentFileName: '',
    completedFiles: 0,
    totalFiles: 0,
    progress: 0,
    statusMessage: ''
  };
  @StorageProp(STORAGE_ERROR_MSG) errorMsg: string = '';

  private tabsController: TabsController = new TabsController();
  private incomingFiles: IncomingFileSource = new IncomingFileSource();

  onIncomingChanged(): void {
    this.incomingFiles.setFiles(this.incomingRequest?.files ?? []);
    this.showIncomingSheet = this.incomingRequest !== null;
  }

  private switchTab(index: number): void {
    if (this.currentIndex === index) {
      return;
    }
    this.currentIndex = index;
    this.tabsController.changeIndex(index);
  }

  @Builder
  glassTabItem(title: string, icon: Resource, activeIcon: Resource, index: number) {
    Column({ space: 2 }) {
      SymbolGlyph(this.currentIndex === index ? activeIcon : icon)
        .fontSize(22)
        .fontWeight(this.currentIndex === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor([this.currentIndex === index ? $r('sys.color.brand') : $r('sys.color.font_secondary')])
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
    .animation({ duration: 220, curve: Curve.FastOutSlowIn })
    .onClick(() => this.switchTab(index))
  }

  @Builder
  incomingRequestSheet() {
    Column({ space: 16 }) {
      if (this.incomingRequest !== null) {
        Text(`来自 ${this.incomingRequest.senderAlias} (${this.incomingRequest.ip}) · 共 ${this.incomingRequest.files.length} 个文件`)
          .fontSize(14)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')

        List() {
          LazyForEach(this.incomingFiles, (f: IncomingFileInfo) => {
            ListItem() {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.doc_text'))
                  .fontSize(18)
                  .fontColor([$r('sys.color.brand')])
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
            }
          }, (f: IncomingFileInfo) => f.id)
        }
        .width('100%')
        .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 42, endMargin: 14 })
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .borderRadius(16)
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

          Button('接收', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(44)
            .backgroundColor($r('sys.color.brand'))
            .fontColor('#FFFFFF')
            .onClick(() => {
              if (this.incomingRequest) {
                LocalSendEngine.getInstance().acceptIncomingRequest(this.incomingRequest);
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
          .margin({ top: 8, bottom: 4 })
          .padding({ left: 16, right: 12, top: 10, bottom: 10 })
          .borderRadius(18)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_SM)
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
          .margin({ top: 8, bottom: 4 })
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .borderRadius(18)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_SM)
        }

        Tabs({ barPosition: BarPosition.End, index: this.currentIndex, controller: this.tabsController }) {
          TabContent() {
            ReceiveTab()
          }

          TabContent() {
            SendTab()
          }

          TabContent() {
            SettingsTab()
          }
        }
        .layoutWeight(1)
        .barHeight(0)
        .scrollable(true)
        .onChange((idx: number) => {
          this.currentIndex = idx;
        })
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.topSafeArea })

      // Floating Luminous Glass Capsule Navigation Bar
      Row({ space: 4 }) {
        this.glassTabItem(
          '接收',
          $r('sys.symbol.arrow_down_circle'),
          $r('sys.symbol.arrow_down_circle'),
          0
        )
        this.glassTabItem(
          '发送',
          $r('sys.symbol.paperplane'),
          $r('sys.symbol.paperplane_fill'),
          1
        )
        this.glassTabItem(
          '设置',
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
