import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { formatBytes, inferMimeType, PeerDevice, PendingSendFile, PinPromptRequest } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_PEERS,
  STORAGE_PENDING_SEND_FILES,
  STORAGE_PIN_PROMPT
} from '../service/LocalSendEngine';

@Component
export struct SendTab {
  @StorageProp(STORAGE_PEERS) peers: PeerDevice[] = [];
  @StorageProp(STORAGE_PENDING_SEND_FILES) selectedFiles: PendingSendFile[] = [];
  @StorageProp(STORAGE_PIN_PROMPT) @Watch('onPinPromptChanged') pinPrompt: PinPromptRequest | null = null;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;

  @State showTextSheet: boolean = false;
  @State showManualSheet: boolean = false;
  @State showPinSheet: boolean = false;
  @State draftText: string = '';
  @State manualIp: string = '';
  @State manualPort: string = '53317';
  @State manualAlias: string = '';
  @State manualHttps: boolean = true;
  @State pinInput: string = '';
  @State scanning: boolean = false;
  @State readingFiles: boolean = false;

  onPinPromptChanged(): void {
    this.showPinSheet = this.pinPrompt !== null;
    if (this.showPinSheet) {
      this.pinInput = '';
    }
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message });
    } catch (_err) {
      // ignore
    }
  }

  private confirmClearQueue(): void {
    this.getUIContext().showAlertDialog({
      title: '清空待发列表',
      message: `确定要移除待发送的 ${this.selectedFiles.length} 项内容吗？`,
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
          LocalSendEngine.getInstance().clearPendingSendFiles();
        }
      }
    });
  }

  private async pickFiles(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const docPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      const uris: string[] = await docPicker.select(options);
      await this.appendUris(uris);
    } catch (err) {
      this.showToast(`选择文件取消或失败: ${String(err)}`);
    }
  }

  private async pickPhotos(): Promise<void> {
    try {
      const photoPicker = new photoAccessHelper.PhotoViewPicker();
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE;
      options.maxSelectNumber = 20;
      const result = await photoPicker.select(options);
      if (result && result.photoUris && result.photoUris.length > 0) {
        await this.appendUris(result.photoUris);
      }
    } catch (err) {
      this.showToast(`选择相册取消或失败: ${String(err)}`);
    }
  }

  private async readFileSize(uri: string): Promise<number> {
    try {
      const file: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        return (await fileIo.stat(file.fd)).size;
      } finally {
        await fileIo.close(file.fd);
      }
    } catch (_e) {
      return 0;
    }
  }

  private async appendUris(uris: string[]): Promise<void> {
    this.readingFiles = true;
    try {
      const added: PendingSendFile[] = [];
      for (const uri of uris) {
        const size: number = await this.readFileSize(uri);
        const rawName: string = decodeURIComponent(uri.split('/').pop() ?? `file_${Date.now()}`);
        const item: PendingSendFile = {
          id: `${Date.now()}_${Math.random().toString(36).substring(2, 8)}`,
          fileName: rawName,
          size,
          fileType: inferMimeType(rawName),
          uri
        };
        added.push(item);
      }
      LocalSendEngine.getInstance().addPendingSendFiles(added);
    } finally {
      this.readingFiles = false;
    }
  }

  private addTextMessage(): void {
    const trimmed = this.draftText.trim();
    if (trimmed.length === 0) {
      this.showToast('请输入文本内容');
      return;
    }
    const item: PendingSendFile = {
      id: `txt_${Date.now()}`,
      fileName: `message_${Date.now()}.txt`,
      size: trimmed.length,
      fileType: 'text/plain',
      textContent: trimmed
    };
    LocalSendEngine.getInstance().addPendingSendFiles([item]);
    this.draftText = '';
    this.showTextSheet = false;
  }

  private submitManualPeer(): void {
    const ip = this.manualIp.trim();
    if (ip.length === 0) {
      this.showToast('请输入对方局域网 IP 地址');
      return;
    }
    const port = parseInt(this.manualPort, 10);
    if (isNaN(port) || port < 1 || port > 65535) {
      this.showToast('端口格式无效');
      return;
    }
    LocalSendEngine.getInstance().addManualPeer(ip, port, this.manualHttps, this.manualAlias);
    this.manualIp = '';
    this.manualAlias = '';
    this.showManualSheet = false;
    this.showToast(`已添加设备 ${ip}:${port}`);
  }

  private async submitPinAndRetry(): Promise<void> {
    const req = this.pinPrompt;
    const pin = this.pinInput.trim();
    if (!req || pin.length === 0) {
      this.showToast('请输入 PIN 码');
      return;
    }
    AppStorage.setOrCreate<PinPromptRequest | null>(STORAGE_PIN_PROMPT, null);
    this.showPinSheet = false;
    await LocalSendEngine.getInstance().sendFilesToPeer(req.peer, req.files, pin);
  }

  private async refreshPeers(): Promise<void> {
    this.scanning = true;
    await LocalSendEngine.getInstance().refreshNearbyDevices();
    this.scanning = false;
  }

  private async sendToPeer(peer: PeerDevice): Promise<void> {
    if (this.readingFiles) {
      this.showToast('正在读取所选文件，请稍候');
      return;
    }
    if (this.selectedFiles.length === 0) {
      this.showToast('请先选择要发送的文件、相册或文本');
      return;
    }
    const batch = [...this.selectedFiles];
    await LocalSendEngine.getInstance().sendFilesToPeer(peer, batch);
  }

  private deviceSymbol(deviceType: string): Resource {
    if (deviceType === 'mobile') {
      return $r('sys.symbol.phone');
    }
    return $r('sys.symbol.wifi');
  }

  @Builder
  textComposerSheet() {
    Column({ space: 16 }) {
      TextArea({ placeholder: '输入要发送到附近设备的文本...', text: this.draftText })
        .height(120)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .fontColor($r('sys.color.font_primary'))
        .borderRadius(16)
        .onChange((val: string) => {
          this.draftText = val;
        })

      Button('添加到待发列表', { type: ButtonType.Capsule })
        .width('100%')
        .height(44)
        .backgroundColor($r('sys.color.brand'))
        .fontColor('#FFFFFF')
        .onClick(() => this.addTextMessage())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  @Builder
  manualPeerSheet() {
    Column({ space: 14 }) {
      TextInput({ placeholder: '对方 IP 地址（如 192.168.1.100）', text: this.manualIp })
        .height(44)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .fontColor($r('sys.color.font_primary'))
        .borderRadius(12)
        .onChange((val: string) => {
          this.manualIp = val;
        })

      Row({ space: 10 }) {
        TextInput({ placeholder: '端口 (53317)', text: this.manualPort })
          .type(InputType.Number)
          .layoutWeight(1)
          .height(44)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_primary'))
          .borderRadius(12)
          .onChange((val: string) => {
            this.manualPort = val;
          })

        TextInput({ placeholder: '备注名称（可选）', text: this.manualAlias })
          .layoutWeight(1)
          .height(44)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_primary'))
          .borderRadius(12)
          .onChange((val: string) => {
            this.manualAlias = val;
          })
      }
      .width('100%')

      Row() {
        Text('使用 HTTPS 加密')
          .fontSize(15)
          .fontColor($r('sys.color.font_primary'))
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.manualHttps })
          .selectedColor($r('sys.color.brand'))
          .onChange((isOn: boolean) => {
            this.manualHttps = isOn;
          })
      }
      .width('100%')

      Button('添加设备', { type: ButtonType.Capsule })
        .width('100%')
        .height(44)
        .backgroundColor($r('sys.color.brand'))
        .fontColor('#FFFFFF')
        .onClick(() => this.submitManualPeer())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  @Builder
  pinPromptSheet() {
    Column({ space: 16 }) {
      Text(`${this.pinPrompt?.peer.alias ?? '对方设备'} 启用了 PIN 保护，请输入对方设置的 PIN 码：`)
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')

      TextInput({ placeholder: '输入 PIN 码', text: this.pinInput })
        .height(44)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .fontColor($r('sys.color.font_primary'))
        .borderRadius(12)
        .onChange((val: string) => {
          this.pinInput = val;
        })

      Button('确认发送', { type: ButtonType.Capsule })
        .width('100%')
        .height(44)
        .backgroundColor($r('sys.color.brand'))
        .fontColor('#FFFFFF')
        .onClick(() => this.submitPinAndRetry())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 28 })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        // Large Title Header
        Row({ space: 10 }) {
          Text('发送')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
          Blank()

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(20)
              .fontColor([$r('sys.color.font_primary')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .onClick(() => {
            this.showManualSheet = true;
          })
          .bindSheet($$this.showManualSheet, this.manualPeerSheet(), {
            title: { title: '手动添加设备' },
            showClose: true,
            detents: [SheetSize.FIT_CONTENT],
            dragBar: true,
            blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
            backgroundColor: Color.Transparent
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(20)
              .fontColor([$r('sys.color.font_primary')])
          }
          .width(40)
          .height(40)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .enabled(!this.scanning)
          .onClick(() => this.refreshPeers())
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 8, bottom: 4 })

        // Quick Action 3-Tile Row: 文件 / 相册 / 文本
        Row({ space: 10 }) {
          Column({ space: 8 }) {
            Column() {
              SymbolGlyph($r('sys.symbol.folder'))
                .fontSize(22)
                .fontColor([$r('sys.color.brand')])
            }
            .width(42)
            .height(42)
            .borderRadius(14)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .justifyContent(FlexAlign.Center)

            Text('文件')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('多选文档')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(20)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => this.pickFiles())

          Column({ space: 8 }) {
            Column() {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(22)
                .fontColor([$r('sys.color.brand')])
            }
            .width(42)
            .height(42)
            .borderRadius(14)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .justifyContent(FlexAlign.Center)

            Text('相册')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('图片视频')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(20)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => this.pickPhotos())

          Column({ space: 8 }) {
            Column() {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(22)
                .fontColor([$r('sys.color.brand')])
            }
            .width(42)
            .height(42)
            .borderRadius(14)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .justifyContent(FlexAlign.Center)

            Text('文本')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('跨端快传')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .borderRadius(20)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            this.showTextSheet = true;
          })
          .bindSheet($$this.showTextSheet, this.textComposerSheet(), {
            title: { title: '发送文本消息' },
            showClose: true,
            detents: [SheetSize.FIT_CONTENT],
            dragBar: true,
            blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
            backgroundColor: Color.Transparent
          })
        }
        .width('100%')
        .enabled(!this.readingFiles)

        // Pending Send Queue
        if (this.selectedFiles.length > 0) {
          Column({ space: 8 }) {
            Row() {
              Text(`待发送 (${this.selectedFiles.length})`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
              Blank()
              Text('清空')
                .fontSize(13)
                .fontColor($r('sys.color.warning'))
                .enabled(!this.readingFiles)
                .onClick(() => this.confirmClearQueue())
            }
            .width('100%')
            .padding({ left: 8, right: 8 })

            Column() {
              ForEach(this.selectedFiles, (f: PendingSendFile, index: number) => {
                Row({ space: 12 }) {
                  SymbolGlyph(f.textContent !== undefined ? $r('sys.symbol.message') : $r('sys.symbol.doc_text'))
                    .fontSize(20)
                    .fontColor([$r('sys.color.brand')])

                  Column({ space: 2 }) {
                    Text(f.textContent !== undefined ? f.textContent : f.fileName)
                      .fontSize(15)
                      .fontColor($r('sys.color.font_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(formatBytes(f.size))
                      .fontSize(12)
                      .fontColor($r('sys.color.font_secondary'))
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Button({ type: ButtonType.Circle }) {
                    SymbolGlyph($r('sys.symbol.xmark'))
                      .fontSize(14)
                      .fontColor([$r('sys.color.font_secondary')])
                  }
                  .width(28)
                  .height(28)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .onClick(() => LocalSendEngine.getInstance().removePendingSendFile(f.id))
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })

                if (index < this.selectedFiles.length - 1) {
                  Divider()
                    .color($r('sys.color.comp_divider'))
                    .margin({ left: 48, right: 16 })
                }
              }, (f: PendingSendFile) => f.id)
            }
            .width('100%')
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .borderRadius(20)
          }
          .width('100%')
        }

        // Nearby Devices Section
        Column({ space: 10 }) {
          Row() {
            Text('附近与收藏设备')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_secondary'))
            Blank()
            Text(this.scanning ? '正在扫描...' : '点击设备即可发送')
              .fontSize(12)
              .fontColor($r('sys.color.font_tertiary'))
          }
          .width('100%')
          .padding({ left: 8, right: 8 })

          if (this.peers.length === 0) {
            Column({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.wifi'))
                .fontSize(32)
                .fontColor([$r('sys.color.font_tertiary')])
              Text('暂未发现附近设备')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
              Text('请确认双方连接同一 Wi-Fi，可点右上角刷新扫描或点击 + 手动添加 IP')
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
              ForEach(this.peers, (peer: PeerDevice, index: number) => {
                Row({ space: 10 }) {
                  Column() {
                    SymbolGlyph(this.deviceSymbol(peer.deviceType))
                      .fontSize(22)
                      .fontColor([$r('sys.color.brand')])
                  }
                  .width(44)
                  .height(44)
                  .borderRadius(14)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .justifyContent(FlexAlign.Center)

                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(peer.alias)
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (peer.protocol === 'https') {
                        SymbolGlyph($r('sys.symbol.lock_shield'))
                          .fontSize(13)
                          .fontColor([$r('sys.color.brand')])
                      }
                    }
                    Text(`${peer.deviceModel || peer.deviceType} · ${peer.ip}:${peer.port}`)
                      .fontSize(12)
                      .fontColor($r('sys.color.font_secondary'))
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Button({ type: ButtonType.Circle }) {
                    SymbolGlyph(peer.isFavorite ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
                      .fontSize(16)
                      .fontColor([peer.isFavorite ? '#FFB800' : $r('sys.color.font_tertiary')])
                  }
                  .width(34)
                  .height(34)
                  .backgroundColor(Color.Transparent)
                  .onClick(() => {
                    LocalSendEngine.getInstance().toggleFavorite(peer);
                  })

                  Button('发送', { type: ButtonType.Capsule })
                    .height(34)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .backgroundColor($r('sys.color.brand'))
                    .fontColor('#FFFFFF')
                    .padding({ left: 14, right: 14 })
                    .onClick(() => this.sendToPeer(peer))
                }
                .width('100%')
                .padding({ left: 16, right: 14, top: 14, bottom: 14 })
                .onClick(() => this.sendToPeer(peer))

                if (index < this.peers.length - 1) {
                  Divider()
                    .color($r('sys.color.comp_divider'))
                    .margin({ left: 70, right: 16 })
                }
              }, (peer: PeerDevice) => `${peer.fingerprint}_${peer.isFavorite ? '1' : '0'}`)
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
    .bindSheet($$this.showPinSheet, this.pinPromptSheet(), {
      title: { title: '需要 PIN 码' },
      showClose: true,
      detents: [SheetSize.FIT_CONTENT],
      dragBar: true,
      blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
      backgroundColor: Color.Transparent,
      onDisappear: () => {
        AppStorage.setOrCreate<PinPromptRequest | null>(STORAGE_PIN_PROMPT, null);
      }
    })
  }
}
