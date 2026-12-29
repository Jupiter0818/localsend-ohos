import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { AppStrings, getStrings } from '../i18n/Strings';
import { formatBytes, inferMimeType, PeerDevice, PendingSendFile, PinPromptRequest } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_LANGUAGE,
  STORAGE_PEERS,
  STORAGE_PENDING_SEND_FILES,
  STORAGE_PIN_PROMPT,
  STORAGE_TOP_SAFE_AREA
} from '../service/LocalSendEngine';

@Component
export struct SendTab {
  @StorageProp(STORAGE_PEERS) peers: PeerDevice[] = [];
  @StorageProp(STORAGE_PENDING_SEND_FILES) selectedFiles: PendingSendFile[] = [];
  @StorageProp(STORAGE_PIN_PROMPT) @Watch('onPinPromptChanged') pinPrompt: PinPromptRequest | null = null;
  @StorageProp(STORAGE_TOP_SAFE_AREA) topSafeArea: number = 0;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;
  @StorageProp(STORAGE_LANGUAGE) language: string = 'system';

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
  @State scanRotateAngle: number = 0;
  @State pressedTile: number = -1;

  private s(): AppStrings {
    return getStrings(this.language);
  }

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
        value: this.s().cancelBtn,
        action: () => {}
      },
      secondaryButton: {
        value: this.s().clearBtn,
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
      this.appendUris(uris);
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
        this.appendUris(result.photoUris);
      }
    } catch (err) {
      this.showToast(`选择相册取消或失败: ${String(err)}`);
    }
  }

  private appendUris(uris: string[]): void {
    const added: PendingSendFile[] = [];
    for (const uri of uris) {
      let size = 0;
      try {
        const f = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
        size = fileIo.statSync(f.fd).size;
        fileIo.closeSync(f.fd);
      } catch (_e) {
        size = 0;
      }
      const rawName = decodeURIComponent(uri.split('/').pop() ?? `file_${Date.now()}`);
      added.push({
        id: `${Date.now()}_${Math.random().toString(36).substring(2, 8)}`,
        fileName: rawName,
        size,
        fileType: inferMimeType(rawName),
        uri
      });
    }
    LocalSendEngine.getInstance().addPendingSendFiles(added);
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
    try {
      this.getUIContext().animateTo({ duration: 700, curve: Curve.EaseInOut }, () => {
        this.scanRotateAngle += 360;
      });
    } catch (_e) {
      // ignore
    }
    await LocalSendEngine.getInstance().refreshNearbyDevices();
    this.scanning = false;
  }

  private async sendToPeer(peer: PeerDevice): Promise<void> {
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

  private totalSelectedBytes(): number {
    let total = 0;
    for (const f of this.selectedFiles) {
      total += f.size;
    }
    return total;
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
    Stack({ alignContent: Alignment.Top }) {
      // Static ambient top-right glow cached as a GPU layer
      Column()
        .width('100%')
        .height(300)
        .radialGradient({
          center: ['78%', '12%'],
          radius: '90%',
          colors: [
            ['#240A59F7', 0.0],
            ['#1000B4AA', 0.48],
            ['#00000000', 1.0]
          ]
        })
        .renderGroup(true)

      Scroll() {
        Column({ space: 18 }) {
          // Header: Large Bold Title + Optical Glass Circle Actions
          Row({ space: 10 }) {
            Text(this.s().tabSend)
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
            Blank()

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.plus'))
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
              this.showManualSheet = true;
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(19)
                .fontColor([$r('sys.color.font_primary')])
                .rotate({ angle: this.scanRotateAngle })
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
            .enabled(!this.scanning)
            .onClick(() => this.refreshPeers())
          }
          .width('100%')
          .padding({ left: 4, right: 4 })

          // Bento Glass Action Zone: 2 Primary Hero Cards + 1 Slim Text Bar
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              // Hero Card 1: Files
              Column({ space: 12 }) {
                Column() {
                  SymbolGlyph($r('sys.symbol.folder'))
                    .fontSize(24)
                    .fontColor(['#0A59F7'])
                }
                .width(46)
                .height(46)
                .borderRadius(15)
                .backgroundColor('#1A0A59F7')
                .justifyContent(FlexAlign.Center)

                Column({ space: 2 }) {
                  Text(this.s().fileTile)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('sys.color.font_primary'))
                  Text(this.s().fileTileSub)
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
              }
              .layoutWeight(1)
              .padding(16)
              .alignItems(HorizontalAlign.Start)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .opacity(0.94)
              .borderRadius(22)
              .border({ width: 0.6, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_XS)
              .scale({
                x: this.pressedTile === 0 ? 0.95 : 1.0,
                y: this.pressedTile === 0 ? 0.95 : 1.0
              })
              .animation({ curve: curves.springMotion(0.3, 0.75) })
              .onTouch((e: TouchEvent) => {
                if (e.type === TouchType.Down) {
                  this.pressedTile = 0;
                } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
                  this.pressedTile = -1;
                }
              })
              .onClick(() => this.pickFiles())

              // Hero Card 2: Gallery
              Column({ space: 12 }) {
                Column() {
                  SymbolGlyph($r('sys.symbol.doc_text'))
                    .fontSize(24)
                    .fontColor(['#00A896'])
                }
                .width(46)
                .height(46)
                .borderRadius(15)
                .backgroundColor('#1A00A896')
                .justifyContent(FlexAlign.Center)

                Column({ space: 2 }) {
                  Text(this.s().galleryTile)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('sys.color.font_primary'))
                  Text(this.s().galleryTileSub)
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
              }
              .layoutWeight(1)
              .padding(16)
              .alignItems(HorizontalAlign.Start)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .opacity(0.94)
              .borderRadius(22)
              .border({ width: 0.6, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_XS)
              .scale({
                x: this.pressedTile === 1 ? 0.95 : 1.0,
                y: this.pressedTile === 1 ? 0.95 : 1.0
              })
              .animation({ curve: curves.springMotion(0.3, 0.75) })
              .onTouch((e: TouchEvent) => {
                if (e.type === TouchType.Down) {
                  this.pressedTile = 1;
                } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
                  this.pressedTile = -1;
                }
              })
              .onClick(() => this.pickPhotos())
            }
            .width('100%')

            // Slim Glass Row: Text / Clipboard
            Row({ space: 12 }) {
              Column() {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(20)
                  .fontColor(['#7C5CFF'])
              }
              .width(38)
              .height(38)
              .borderRadius(12)
              .backgroundColor('#1A7C5CFF')
              .justifyContent(FlexAlign.Center)

              Column({ space: 2 }) {
                Text(this.s().textTile)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                Text(this.s().textTileSub)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(18)
                .fontColor([$r('sys.color.font_tertiary')])
            }
            .width('100%')
            .padding({ left: 14, right: 16, top: 12, bottom: 12 })
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .opacity(0.94)
            .borderRadius(20)
            .border({ width: 0.6, color: $r('sys.color.comp_divider') })
            .shadow(ShadowStyle.OUTER_DEFAULT_XS)
            .scale({
              x: this.pressedTile === 2 ? 0.97 : 1.0,
              y: this.pressedTile === 2 ? 0.97 : 1.0
            })
            .animation({ curve: curves.springMotion(0.3, 0.75) })
            .onTouch((e: TouchEvent) => {
              if (e.type === TouchType.Down) {
                this.pressedTile = 2;
              } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
                this.pressedTile = -1;
              }
            })
            .onClick(() => {
              this.showTextSheet = true;
            })
          }
          .width('100%')

          // Pending Selection Dock (appears smoothly when items are picked)
          if (this.selectedFiles.length > 0) {
            Column({ space: 10 }) {
              Row() {
                Text(`${this.s().pendingSend} · ${this.selectedFiles.length} (${formatBytes(this.totalSelectedBytes())})`)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_secondary'))
                Blank()
                Text(this.s().clearBtn)
                  .fontSize(13)
                  .fontColor($r('sys.color.warning'))
                  .onClick(() => this.confirmClearQueue())
              }
              .width('100%')
              .padding({ left: 6, right: 6 })

              Column() {
                ForEach(this.selectedFiles, (f: PendingSendFile, index: number) => {
                  Row({ space: 12 }) {
                    SymbolGlyph(f.textContent !== undefined ? $r('sys.symbol.message') : $r('sys.symbol.doc_text'))
                      .fontSize(19)
                      .fontColor([$r('sys.color.brand')])

                    Column({ space: 2 }) {
                      Text(f.textContent !== undefined ? f.textContent : f.fileName)
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(formatBytes(f.size))
                        .fontSize(11)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.xmark'))
                        .fontSize(13)
                        .fontColor([$r('sys.color.font_secondary')])
                    }
                    .width(26)
                    .height(26)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .onClick(() => LocalSendEngine.getInstance().removePendingSendFile(f.id))
                  }
                  .width('100%')
                  .padding({ left: 16, right: 14, top: 11, bottom: 11 })
                  .transition(
                    TransitionEffect.OPACITY
                      .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
                      .animation({ duration: 220, curve: Curve.FastOutSlowIn })
                  )

                  if (index < this.selectedFiles.length - 1) {
                    Divider()
                      .color($r('sys.color.comp_divider'))
                      .margin({ left: 46, right: 14 })
                  }
                }, (f: PendingSendFile) => f.id)

                Divider()
                  .color($r('sys.color.comp_divider'))

                // Footer action: Share via Link QR
                Row({ space: 8 }) {
                  SymbolGlyph($r('sys.symbol.wifi'))
                    .fontSize(16)
                    .fontColor([$r('sys.color.brand')])
                  Text(this.s().shareViaLinkBtn)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.brand'))
                }
                .width('100%')
                .height(44)
                .justifyContent(FlexAlign.Center)
                .onClick(() => {
                  LocalSendEngine.getInstance().startWebDownloadShare([...this.selectedFiles]);
                })
              }
              .width('100%')
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .opacity(0.94)
              .borderRadius(22)
              .border({ width: 0.6, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_XS)
            }
            .width('100%')
          }

          // Nearby & Favorite Devices Section
          Column({ space: 10 }) {
            Row() {
              Text(this.s().nearbyDevices)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
              Blank()
              Text(this.scanning ? this.s().scanningText : this.s().tapToSendHint)
                .fontSize(12)
                .fontColor($r('sys.color.font_tertiary'))
            }
            .width('100%')
            .padding({ left: 6, right: 6 })

            if (this.peers.length === 0) {
              Column({ space: 12 }) {
                Column() {
                  SymbolGlyph($r('sys.symbol.wifi'))
                    .fontSize(28)
                    .fontColor([$r('sys.color.brand')])
                }
                .width(56)
                .height(56)
                .borderRadius(28)
                .backgroundColor('#140A59F7')
                .justifyContent(FlexAlign.Center)

                Text(this.s().noPeersTitle)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))

                Text(this.s().noPeersDesc)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                  .textAlign(TextAlign.Center)
                  .padding({ left: 12, right: 12 })

                Button(this.scanning ? this.s().scanningText : '扫描附近设备', { type: ButtonType.Capsule })
                  .height(36)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .fontColor($r('sys.color.brand'))
                  .padding({ left: 18, right: 18 })
                  .enabled(!this.scanning)
                  .onClick(() => this.refreshPeers())
              }
              .width('100%')
              .padding({ top: 28, bottom: 28, left: 20, right: 20 })
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .opacity(0.94)
              .borderRadius(22)
              .border({ width: 0.6, color: $r('sys.color.comp_divider') })
              .shadow(ShadowStyle.OUTER_DEFAULT_XS)
              .alignItems(HorizontalAlign.Center)
            } else {
              Column({ space: 10 }) {
                ForEach(this.peers, (peer: PeerDevice) => {
                  Row({ space: 12 }) {
                    // Device icon badge
                    Column() {
                      SymbolGlyph(this.deviceSymbol(peer.deviceType))
                        .fontSize(22)
                        .fontColor([$r('sys.color.brand')])
                    }
                    .width(46)
                    .height(46)
                    .borderRadius(15)
                    .backgroundColor('#140A59F7')
                    .justifyContent(FlexAlign.Center)

                    // Device details (spacious, never cramped)
                    Column({ space: 4 }) {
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
                      Text(`${peer.deviceModel || peer.deviceType} · ${peer.ip}`)
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    // Star favorite button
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

                    // Sleek circular send icon button
                    Button({ type: ButtonType.Circle }) {
                      SymbolGlyph($r('sys.symbol.paperplane_fill'))
                        .fontSize(16)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(36)
                    .height(36)
                    .backgroundColor($r('sys.color.brand'))
                    .onClick(() => this.sendToPeer(peer))
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 14, bottom: 14 })
                  .backgroundColor($r('sys.color.comp_background_list_card'))
                  .opacity(0.94)
                  .borderRadius(20)
                  .border({ width: 0.6, color: $r('sys.color.comp_divider') })
                  .shadow(ShadowStyle.OUTER_DEFAULT_XS)
                  .transition(
                    TransitionEffect.OPACITY
                      .combine(TransitionEffect.translate({ y: 12 }))
                      .animation({ duration: 260, curve: Curve.FastOutSlowIn })
                  )
                  .onClick(() => this.sendToPeer(peer))
                }, (peer: PeerDevice) => `${peer.fingerprint}_${peer.isFavorite ? '1' : '0'}`)
              }
              .width('100%')
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.topSafeArea + 10, bottom: 100 + this.bottomSafeArea })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      // Dedicated zero-size sheet hosts
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showManualSheet, this.manualPeerSheet(), {
          title: { title: '手动添加设备' },
          showClose: true,
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true,
          blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
          backgroundColor: Color.Transparent
        })

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showTextSheet, this.textComposerSheet(), {
          title: { title: '发送文本消息' },
          showClose: true,
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true,
          blurStyle: BlurStyle.COMPONENT_ULTRA_THICK,
          backgroundColor: Color.Transparent
        })

      Column()
        .width(0)
        .height(0)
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
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
