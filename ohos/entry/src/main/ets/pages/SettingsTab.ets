import { AppStrings, getStrings } from '../i18n/Strings';
import { AppSettings, generateRandomAlias } from '../model/Types';
import {
  LocalSendEngine,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_LANGUAGE,
  STORAGE_SAVE_DIR,
  STORAGE_SETTINGS,
  STORAGE_TOP_SAFE_AREA
} from '../service/LocalSendEngine';

@Component
export struct SettingsTab {
  @StorageProp(STORAGE_SETTINGS) @Watch('onSettingsChanged') settings: AppSettings = {
    alias: 'HarmonyOS',
    port: 53317,
    https: true,
    quickSave: false,
    themeMode: 'system',
    pin: '',
    language: 'system'
  };
  @StorageProp(STORAGE_SAVE_DIR) saveDir: string = '';
  @StorageProp(STORAGE_TOP_SAFE_AREA) topSafeArea: number = 0;
  @StorageProp(STORAGE_BOTTOM_SAFE_AREA) bottomSafeArea: number = 0;
  @StorageProp(STORAGE_LANGUAGE) language: string = 'system';

  @State aliasInput: string = '';
  @State portInput: string = '53317';
  @State pinInput: string = '';
  @State httpsEnabled: boolean = true;
  @State quickSaveEnabled: boolean = false;
  @State themeMode: string = 'system';
  @State langSelection: string = 'system';
  @State saving: boolean = false;

  private s(): AppStrings {
    return getStrings(this.language);
  }

  aboutToAppear(): void {
    this.syncFromSettings();
  }

  onSettingsChanged(): void {
    this.syncFromSettings();
  }

  private syncFromSettings(): void {
    this.aliasInput = this.settings.alias;
    this.portInput = `${this.settings.port}`;
    this.pinInput = this.settings.pin || '';
    this.httpsEnabled = this.settings.https;
    this.quickSaveEnabled = this.settings.quickSave;
    this.themeMode = this.settings.themeMode || 'system';
    this.langSelection = this.settings.language || 'system';
  }

  private async selectThemeMode(mode: string): Promise<void> {
    this.themeMode = mode;
    await LocalSendEngine.getInstance().updateSettings(
      {
        alias: this.settings.alias,
        port: this.settings.port,
        https: this.settings.https,
        quickSave: this.settings.quickSave,
        themeMode: mode,
        pin: this.settings.pin,
        language: this.settings.language
      },
      false
    );
  }

  private async selectLanguage(lang: string): Promise<void> {
    this.langSelection = lang;
    await LocalSendEngine.getInstance().updateSettings(
      {
        alias: this.settings.alias,
        port: this.settings.port,
        https: this.settings.https,
        quickSave: this.settings.quickSave,
        themeMode: this.settings.themeMode,
        pin: this.settings.pin,
        language: lang
      },
      false
    );
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message });
    } catch (_err) {
      // ignore
    }
  }

  private async saveAndRestart(): Promise<void> {
    const alias = this.aliasInput.trim();
    if (alias.length === 0) {
      this.showToast('设备名称不能为空');
      return;
    }
    const parsedPort = parseInt(this.portInput, 10);
    if (isNaN(parsedPort) || parsedPort < 1024 || parsedPort > 65535) {
      this.showToast('端口必须在 1024 ~ 65535 之间');
      return;
    }

    this.saving = true;
    await LocalSendEngine.getInstance().updateSettings(
      {
        alias,
        port: parsedPort,
        https: this.httpsEnabled,
        quickSave: this.quickSaveEnabled,
        themeMode: this.themeMode,
        pin: this.pinInput.trim(),
        language: this.langSelection
      },
      true
    );
    this.saving = false;
    this.showToast('设置已保存并重启服务');
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Static top ambient glow cached as GPU layer
      Column()
        .width('100%')
        .height(240)
        .radialGradient({
          center: ['25%', '10%'],
          radius: '85%',
          colors: [
            ['#1E0A59F7', 0.0],
            ['#0C00B4AA', 0.5],
            ['#00000000', 1.0]
          ]
        })
        .renderGroup(true)

      Scroll() {
      Column({ space: 16 }) {
        // Large Title Header
        Row() {
          Text(this.s().tabSettings)
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 8, bottom: 4 })

        // Appearance / Dark-Light Mode Group
        Column({ space: 8 }) {
          Text(this.s().appearanceSection)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 8 })

          Row({ space: 8 }) {
            Button(this.s().themeSystem, { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.themeMode === 'system' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.themeMode === 'system' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.themeMode === 'system' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectThemeMode('system'))

            Button(this.s().themeLight, { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.themeMode === 'light' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.themeMode === 'light' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.themeMode === 'light' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectThemeMode('light'))

            Button(this.s().themeDark, { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.themeMode === 'dark' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.themeMode === 'dark' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.themeMode === 'dark' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectThemeMode('dark'))
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .opacity(0.94)
          .borderRadius(22)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_XS)
        }
        .width('100%')

        // Language Switcher Group
        Column({ space: 8 }) {
          Text(this.s().languageSection)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 8 })

          Row({ space: 8 }) {
            Button(this.s().langSystem, { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.langSelection === 'system' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.langSelection === 'system' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.langSelection === 'system' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectLanguage('system'))

            Button('中文', { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.langSelection === 'zh' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.langSelection === 'zh' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.langSelection === 'zh' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectLanguage('zh'))

            Button('English', { type: ButtonType.Capsule })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(this.langSelection === 'en' ? FontWeight.Medium : FontWeight.Normal)
              .backgroundColor(this.langSelection === 'en' ? $r('sys.color.brand') : $r('sys.color.comp_background_tertiary'))
              .fontColor(this.langSelection === 'en' ? '#FFFFFF' : $r('sys.color.font_primary'))
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
              .onClick(() => this.selectLanguage('en'))
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .opacity(0.94)
          .borderRadius(22)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_XS)
        }
        .width('100%')

        // Group 1: Network & Identity
        Column({ space: 8 }) {
          Text(this.s().networkSection)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 8 })

          Column() {
            // Alias row
            Column({ space: 8 }) {
              Row() {
                Text(this.s().aliasLabel)
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                Blank()
                Text(this.s().randomAliasBtn)
                  .fontSize(14)
                  .fontColor($r('sys.color.brand'))
                  .onClick(() => {
                    this.aliasInput = generateRandomAlias();
                  })
              }
              .width('100%')

              TextInput({ text: this.aliasInput, placeholder: '输入设备别名' })
                .height(42)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .borderRadius(12)
                .onChange((val: string) => {
                  this.aliasInput = val;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })

            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ left: 16, right: 16 })

            // Port row
            Row({ space: 12 }) {
              Text('监听端口')
                .fontSize(16)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)

              TextInput({ text: this.portInput, placeholder: '53317' })
                .type(InputType.Number)
                .width(110)
                .height(38)
                .textAlign(TextAlign.End)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .borderRadius(10)
                .onChange((val: string) => {
                  this.portInput = val;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })

            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ left: 16, right: 16 })

            // Receive PIN row
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('接收 PIN 码')
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                Text('留空表示无需 PIN 码')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              TextInput({ text: this.pinInput, placeholder: '可选' })
                .width(110)
                .height(38)
                .textAlign(TextAlign.End)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .fontColor($r('sys.color.font_primary'))
                .borderRadius(10)
                .onChange((val: string) => {
                  this.pinInput = val;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })

            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ left: 16, right: 16 })

            // HTTPS toggle row
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('HTTPS 加密传输')
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                Text('启用双向 TLS 证书校验')
                  .fontSize(13)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.httpsEnabled })
                .selectedColor($r('sys.color.brand'))
                .onChange((isOn: boolean) => {
                  this.httpsEnabled = isOn;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })

            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ left: 16, right: 16 })

            // Quick Save toggle row
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('快速保存')
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                Text('收到传输请求时自动接受')
                  .fontSize(13)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.quickSaveEnabled })
                .selectedColor($r('sys.color.brand'))
                .onChange((isOn: boolean) => {
                  this.quickSaveEnabled = isOn;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          }
          .width('100%')
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .opacity(0.94)
          .borderRadius(22)
          .border({ width: 0.6, color: $r('sys.color.comp_divider') })
          .shadow(ShadowStyle.OUTER_DEFAULT_XS)
        }
        .width('100%')

        // Save primary capsule button
        Button(this.saving ? this.s().restartingBtn : this.s().saveAndRestartBtn, { type: ButtonType.Capsule })
          .width('100%')
          .height(44)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .backgroundColor($r('sys.color.brand'))
          .fontColor('#FFFFFF')
          .enabled(!this.saving)
          .onClick(() => this.saveAndRestart())

        // Group 2: Storage info
        Column({ space: 8 }) {
          Text(this.s().storageSection)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 8 })

          Column() {
            Column({ space: 4 }) {
              Text(this.s().saveDirLabel)
                .fontSize(16)
                .fontColor($r('sys.color.font_primary'))
                .width('100%')
              Text(this.saveDir || '...')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })

            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ left: 16, right: 16 })

            Row() {
              Text(this.s().coreProtocolLabel)
                .fontSize(16)
                .fontColor($r('sys.color.font_primary'))
              Blank()
              Text('LocalSend Rust Core v2.2')
                .fontSize(14)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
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
      .width('100%')
      .padding({ left: 16, right: 16, top: this.topSafeArea + 8, bottom: 96 + this.bottomSafeArea })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
