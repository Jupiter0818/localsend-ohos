import { common, ConfigurationConstant, Want } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import localsendNative, { SendFileItem, WebShareFile } from 'liblocalsend_ohos.so';
import {
  AppSettings,
  formatSpeed,
  IncomingFileInfo,
  IncomingRequest,
  inferMimeType,
  isMediaFile,
  PeerDevice,
  PendingSendFile,
  PinPromptRequest,
  ReceivedRecord,
  StoredSecurityContext,
  TransferProgressState,
  WebShareState
} from '../model/Types';
import { LiveViewService } from './LiveViewService';
import { SettingsService } from './SettingsService';

const TAG = 'LocalSendEngine';
const DOMAIN = 0x0001;

// AppStorage keys shared with ArkUI components
export const STORAGE_SETTINGS = 'ls_settings';
export const STORAGE_SERVER_RUNNING = 'ls_server_running';
export const STORAGE_LOCAL_IPS = 'ls_local_ips';
export const STORAGE_PEERS = 'ls_peers';
export const STORAGE_INCOMING_REQ = 'ls_incoming_request';
export const STORAGE_RECEIVED_LIST = 'ls_received_list';
export const STORAGE_TRANSFER_PROGRESS = 'ls_transfer_progress';
export const STORAGE_ERROR_MSG = 'ls_error_msg';
export const STORAGE_SAVE_DIR = 'ls_save_dir';
export const STORAGE_PENDING_SEND_FILES = 'ls_pending_send_files';
export const STORAGE_ACTIVE_TAB = 'ls_active_tab';
export const STORAGE_PIN_PROMPT = 'ls_pin_prompt';
export const STORAGE_TOP_SAFE_AREA = 'ls_top_safe_area';
export const STORAGE_BOTTOM_SAFE_AREA = 'ls_bottom_safe_area';
export const STORAGE_WEB_SHARE_STATE = 'ls_web_share_state';
export const STORAGE_FINGERPRINT = 'ls_fingerprint';
export const STORAGE_LANGUAGE = 'ls_language';

interface RawFileDto {
  id: string;
  fileName: string;
  size: number;
  fileType: string;
  preview?: string;
}

interface RawServerEvent {
  type: string;
  ip?: string;
  alias?: string;
  version?: string;
  deviceModel?: string;
  deviceType?: string;
  fingerprint?: string;
  port?: number;
  protocol?: string;
  download?: boolean;
  sessionId?: string;
  senderAlias?: string;
  senderModel?: string;
  files?: Record<string, RawFileDto>;
  fileId?: string;
  file?: RawFileDto;
  reason?: string;
  error?: string;
}

interface RawDiscoveryDevice {
  alias: string;
  version: string;
  deviceModel?: string;
  deviceType?: string;
  fingerprint: string;
  download: boolean;
  ip: string;
  port: number;
  protocol: string;
}

interface RawDiscoveryEvent {
  type: string;
  device?: RawDiscoveryDevice;
  error?: string;
}

interface RawSendEvent {
  type: string;
  sessionId?: string;
  fileId?: string;
  progress?: number;
  error?: string;
}

export class LocalSendEngine {
  private static instance: LocalSendEngine | null = null;

  private settingsService: SettingsService = new SettingsService();
  private liveViewService: LiveViewService = new LiveViewService();
  private appContext: common.ApplicationContext | null = null;
  private mainWindow: window.Window | null = null;
  private keepScreenOnActive: boolean = false;
  private cacheDir: string = '';
  private settings: AppSettings = {
    alias: 'HarmonyOS',
    port: 53317,
    https: true,
    quickSave: false,
    themeMode: 'system',
    pin: '',
    language: 'system'
  };
  private securityContext: StoredSecurityContext | null = null;
  private saveDir: string = '';
  private peersMap: Map<string, PeerDevice> = new Map();
  private favoritesMap: Map<string, PeerDevice> = new Map();
  private pendingSendFiles: PendingSendFile[] = [];
  private receivedHistory: ReceivedRecord[] = [];
  private activeReceiveSender: string = '';
  private activeReceiveTotalFiles: number = 0;
  private activeReceiveCompletedFiles: number = 0;
  private activeReceiveFiles: Map<string, IncomingFileInfo> = new Map();
  private initialized: boolean = false;

  static getInstance(): LocalSendEngine {
    if (!LocalSendEngine.instance) {
      LocalSendEngine.instance = new LocalSendEngine();
    }
    return LocalSendEngine.instance;
  }

  private initAppStorage(): void {
    AppStorage.setOrCreate<AppSettings>(STORAGE_SETTINGS, this.settings);
    AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
    AppStorage.setOrCreate<string[]>(STORAGE_LOCAL_IPS, []);
    AppStorage.setOrCreate<PeerDevice[]>(STORAGE_PEERS, []);
    AppStorage.setOrCreate<IncomingRequest | null>(STORAGE_INCOMING_REQ, null);
    AppStorage.setOrCreate<ReceivedRecord[]>(STORAGE_RECEIVED_LIST, []);
    AppStorage.setOrCreate<PendingSendFile[]>(STORAGE_PENDING_SEND_FILES, this.pendingSendFiles);
    AppStorage.setOrCreate<number>(STORAGE_ACTIVE_TAB, 0);
    AppStorage.setOrCreate<PinPromptRequest | null>(STORAGE_PIN_PROMPT, null);
    AppStorage.setOrCreate<number>(STORAGE_TOP_SAFE_AREA, 0);
    AppStorage.setOrCreate<number>(STORAGE_BOTTOM_SAFE_AREA, 0);
    AppStorage.setOrCreate<WebShareState>(STORAGE_WEB_SHARE_STATE, {
      active: false,
      mode: 'disabled',
      url: '',
      fileCount: 0
    });
    AppStorage.setOrCreate<TransferProgressState>(STORAGE_TRANSFER_PROGRESS, {
      active: false,
      direction: 'receive',
      peerAlias: '',
      currentFileName: '',
      completedFiles: 0,
      totalFiles: 0,
      progress: 0,
      speedText: '',
      statusMessage: ''
    });
    AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, '');
    AppStorage.setOrCreate<string>(STORAGE_SAVE_DIR, this.saveDir);
    AppStorage.setOrCreate<string>(STORAGE_FINGERPRINT, '');
    AppStorage.setOrCreate<string>(STORAGE_LANGUAGE, this.settings.language);
  }

  setMainWindow(win: window.Window): void {
    this.mainWindow = win;
  }

  private setKeepScreenOn(enable: boolean): void {
    if (this.keepScreenOnActive === enable || !this.mainWindow) {
      return;
    }
    this.keepScreenOnActive = enable;
    this.mainWindow.setWindowKeepScreenOn(enable).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, 'setWindowKeepScreenOn failed: %{public}s', String(err));
    });
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.appContext = context.getApplicationContext();
    this.liveViewService.init(context);
    this.saveDir = `${context.filesDir}/received`;
    this.cacheDir = context.cacheDir;
    this.ensureDirExists(this.saveDir);
    this.initAppStorage();

    try {
      await this.settingsService.init(context);
      this.settings = await this.settingsService.loadSettings();
      AppStorage.setOrCreate<AppSettings>(STORAGE_SETTINGS, this.settings);
      AppStorage.setOrCreate<string>(STORAGE_LANGUAGE, this.settings.language);
      AppStorage.setOrCreate<string>(STORAGE_SAVE_DIR, this.saveDir);
      this.applyThemeMode(this.settings.themeMode);

      const favs = await this.settingsService.loadFavorites();
      for (const fav of favs) {
        this.favoritesMap.set(fav.fingerprint, fav);
      }
      this.publishPeers();

      this.receivedHistory = await this.settingsService.loadReceivedHistory();
      AppStorage.setOrCreate<ReceivedRecord[]>(STORAGE_RECEIVED_LIST, this.receivedHistory);

      if (!localsendNative || typeof localsendNative.generateSecurityContext !== 'function') {
        AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
        AppStorage.setOrCreate<string>(
          STORAGE_ERROR_MSG,
          '原生库 liblocalsend_ohos.so 未加载：请先在终端运行 cd ohos && ./build_rust.sh release 编译 Rust 核心后再重新运行。'
        );
        return;
      }

      this.securityContext = await this.settingsService.loadOrCreateSecurityContext();
      AppStorage.setOrCreate<string>(STORAGE_FINGERPRINT, this.securityContext.certificateHash);
      this.refreshLocalIps();

      await this.startServices();
      this.initialized = true;
    } catch (err) {
      AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `初始化失败: ${String(err)}`);
      hilog.error(DOMAIN, TAG, 'init failed: %{public}s', String(err));
    }
  }

  private ensureDirExists(dirPath: string): void {
    try {
      if (!fileIo.accessSync(dirPath)) {
        fileIo.mkdirSync(dirPath, true);
      }
    } catch (_err) {
      try {
        fileIo.mkdirSync(dirPath, true);
      } catch (mkdirErr) {
        hilog.error(DOMAIN, TAG, 'Failed to create dir %{public}s: %{public}s', dirPath, String(mkdirErr));
      }
    }
  }

  refreshLocalIps(): string[] {
    try {
      const ips = localsendNative.getLocalIpAddresses();
      AppStorage.setOrCreate<string[]>(STORAGE_LOCAL_IPS, ips);
      return ips;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to get local IPs: %{public}s', String(err));
      return [];
    }
  }

  getDeviceModel(): string {
    return deviceInfo.marketName || deviceInfo.productModel || 'HarmonyOS';
  }

  async startServices(): Promise<void> {
    if (!this.securityContext) {
      return;
    }
    AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, '');
    const protocol = this.settings.https ? 'https' : 'http';
    const model = this.getDeviceModel();
    const activePin = this.settings.pin.trim().length > 0 ? this.settings.pin.trim() : undefined;

    try {
      await localsendNative.startServer(
        {
          port: this.settings.port,
          alias: this.settings.alias,
          deviceModel: model,
          deviceType: 'mobile',
          fingerprint: this.securityContext.certificateHash,
          https: this.settings.https,
          certPem: this.securityContext.certificate,
          privateKeyPem: this.securityContext.privateKey,
          pin: activePin,
          verifyChecksums: true
        },
        (eventJson: string) => {
          this.handleServerEvent(eventJson);
        }
      );
      AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, true);
    } catch (err) {
      AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `服务启动失败: ${String(err)}`);
      hilog.error(DOMAIN, TAG, 'startServer failed: %{public}s', String(err));
      return;
    }

    try {
      await localsendNative.startDiscovery(
        {
          port: this.settings.port,
          alias: this.settings.alias,
          deviceModel: model,
          deviceType: 'mobile',
          fingerprint: this.securityContext.certificateHash,
          protocol,
          certPem: this.securityContext.certificate,
          privateKeyPem: this.securityContext.privateKey,
          timeoutMs: 500
        },
        (eventJson: string) => {
          this.handleDiscoveryEvent(eventJson);
        }
      );
      await localsendNative.announceDiscovery();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'startDiscovery failed: %{public}s', String(err));
    }
  }

  async stopServices(): Promise<void> {
    try {
      await localsendNative.stopDiscovery();
    } catch (_err) {
      // ignore
    }
    try {
      await localsendNative.stopServer();
    } catch (_err) {
      // ignore
    }
    AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
  }

  applyThemeMode(themeMode: string): void {
    if (!this.appContext) {
      return;
    }
    try {
      let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      if (themeMode === 'dark') {
        mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      } else if (themeMode === 'light') {
        mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      }
      this.appContext.setColorMode(mode);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'applyThemeMode failed: %{public}s', String(err));
    }
  }

  async updateSettings(next: AppSettings, restartServer: boolean): Promise<void> {
    this.settings = next;
    await this.settingsService.saveSettings(next);
    AppStorage.setOrCreate<AppSettings>(STORAGE_SETTINGS, next);
    AppStorage.setOrCreate<string>(STORAGE_LANGUAGE, next.language);
    this.applyThemeMode(next.themeMode);
    if (restartServer) {
      // startServices() atomically replaces the running server & discovery in Rust
      // without briefly flashing serverRunning=false in the UI.
      await this.startServices();
    }
  }

  async refreshNearbyDevices(): Promise<void> {
    const ips = this.refreshLocalIps();
    try {
      await localsendNative.announceDiscovery();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'announceDiscovery failed: %{public}s', String(err));
    }
    const protocol = this.settings.https ? 'https' : 'http';
    for (const ip of ips) {
      try {
        await localsendNative.scanSubnet(ip, this.settings.port, protocol);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'scanSubnet failed for %{public}s: %{public}s', ip, String(err));
      }
    }
  }

  // ---- Favorites & Manual Peer ----

  private publishPeers(): void {
    const merged: Map<string, PeerDevice> = new Map();

    // Add saved favorites first
    this.favoritesMap.forEach((fav: PeerDevice, key: string) => {
      merged.set(key, {
        alias: fav.alias,
        version: fav.version,
        deviceModel: fav.deviceModel,
        deviceType: fav.deviceType,
        fingerprint: fav.fingerprint,
        ip: fav.ip,
        port: fav.port,
        protocol: fav.protocol,
        download: fav.download,
        isFavorite: true,
        isManual: fav.isManual
      });
    });

    // Overlay live discovered peers
    this.peersMap.forEach((live: PeerDevice, key: string) => {
      merged.set(key, {
        alias: live.alias,
        version: live.version,
        deviceModel: live.deviceModel,
        deviceType: live.deviceType,
        fingerprint: live.fingerprint,
        ip: live.ip,
        port: live.port,
        protocol: live.protocol,
        download: live.download,
        isFavorite: this.favoritesMap.has(key),
        isManual: live.isManual
      });
    });

    const list = Array.from(merged.values());
    list.sort((a: PeerDevice, b: PeerDevice) => {
      const fa = a.isFavorite ? 1 : 0;
      const fb = b.isFavorite ? 1 : 0;
      if (fa !== fb) {
        return fb - fa;
      }
      return a.alias.localeCompare(b.alias);
    });
    AppStorage.setOrCreate<PeerDevice[]>(STORAGE_PEERS, list);
  }

  async toggleFavorite(peer: PeerDevice): Promise<void> {
    if (this.favoritesMap.has(peer.fingerprint)) {
      this.favoritesMap.delete(peer.fingerprint);
    } else {
      this.favoritesMap.set(peer.fingerprint, {
        alias: peer.alias,
        version: peer.version,
        deviceModel: peer.deviceModel,
        deviceType: peer.deviceType,
        fingerprint: peer.fingerprint,
        ip: peer.ip,
        port: peer.port,
        protocol: peer.protocol,
        download: peer.download,
        isFavorite: true,
        isManual: peer.isManual
      });
    }
    await this.settingsService.saveFavorites(Array.from(this.favoritesMap.values()));
    this.publishPeers();
  }

  addManualPeer(ip: string, port: number, https: boolean, alias: string): void {
    const cleanIp = ip.trim();
    const fp = `manual_${cleanIp}_${port}`;
    const peer: PeerDevice = {
      alias: alias.trim().length > 0 ? alias.trim() : cleanIp,
      version: '2.2',
      deviceModel: '手动添加',
      deviceType: 'desktop',
      fingerprint: fp,
      ip: cleanIp,
      port,
      protocol: https ? 'https' : 'http',
      download: false,
      isManual: true
    };
    this.peersMap.set(fp, peer);
    this.publishPeers();
  }

  // ---- Pending Send Queue & System Share ----

  addPendingSendFiles(files: PendingSendFile[]): void {
    if (files.length === 0) {
      return;
    }
    this.pendingSendFiles = [...this.pendingSendFiles, ...files];
    AppStorage.setOrCreate<PendingSendFile[]>(STORAGE_PENDING_SEND_FILES, this.pendingSendFiles);
  }

  removePendingSendFile(id: string): void {
    this.pendingSendFiles = this.pendingSendFiles.filter((f: PendingSendFile) => f.id !== id);
    AppStorage.setOrCreate<PendingSendFile[]>(STORAGE_PENDING_SEND_FILES, this.pendingSendFiles);
  }

  clearPendingSendFiles(): void {
    this.pendingSendFiles = [];
    AppStorage.setOrCreate<PendingSendFile[]>(STORAGE_PENDING_SEND_FILES, []);
  }

  clearReceivedHistory(): void {
    this.receivedHistory = [];
    AppStorage.setOrCreate<ReceivedRecord[]>(STORAGE_RECEIVED_LIST, []);
    this.settingsService.saveReceivedHistory([]);
  }

  // ---- Web Share (Share via Link / Receive via Link) ----

  private cleanWebShareCache(): void {
    if (!this.cacheDir) {
      return;
    }
    const dir = `${this.cacheDir}/web_share`;
    try {
      if (fileIo.accessSync(dir)) {
        fileIo.rmdirSync(dir);
      }
    } catch (_err) {
      // ignore
    }
  }

  async startWebDownloadShare(files: PendingSendFile[]): Promise<boolean> {
    if (!this.securityContext || files.length === 0) {
      return false;
    }
    const ips = this.refreshLocalIps();
    if (ips.length === 0) {
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, '未检测到局域网 IP，请先连接 Wi-Fi');
      return false;
    }

    this.cleanWebShareCache();
    const stageDir = `${this.cacheDir}/web_share`;
    this.ensureDirExists(stageDir);

    const webFiles: WebShareFile[] = [];
    for (const f of files) {
      if (f.textContent !== undefined) {
        webFiles.push({
          id: f.id,
          fileName: f.fileName,
          size: f.size,
          fileType: f.fileType,
          textContent: f.textContent
        });
      } else if (f.uri) {
        const destPath = `${stageDir}/${f.id}_${this.sanitizeFileName(f.fileName)}`;
        try {
          const src = fileIo.openSync(f.uri, fileIo.OpenMode.READ_ONLY);
          try {
            const stat = fileIo.statSync(src.fd);
            fileIo.copyFileSync(src.fd, destPath);
            webFiles.push({
              id: f.id,
              fileName: f.fileName,
              size: stat.size,
              fileType: f.fileType,
              path: destPath
            });
          } finally {
            fileIo.closeSync(src.fd);
          }
        } catch (err) {
          AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `准备网页分享文件失败: ${String(err)}`);
          return false;
        }
      }
    }

    const activePin = this.settings.pin.trim().length > 0 ? this.settings.pin.trim() : undefined;
    try {
      await localsendNative.startServer(
        {
          port: this.settings.port,
          alias: this.settings.alias,
          deviceModel: this.getDeviceModel(),
          deviceType: 'mobile',
          fingerprint: this.securityContext.certificateHash,
          https: false,
          pin: activePin,
          verifyChecksums: true,
          webMode: 'download',
          webFiles,
          webPin: activePin
        },
        (eventJson: string) => {
          this.handleServerEvent(eventJson);
        }
      );
      AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, true);
      AppStorage.setOrCreate<WebShareState>(STORAGE_WEB_SHARE_STATE, {
        active: true,
        mode: 'download',
        url: `http://${ips[0]}:${this.settings.port}`,
        fileCount: webFiles.length
      });
      return true;
    } catch (err) {
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `启动链接分享失败: ${String(err)}`);
      return false;
    }
  }

  async startWebUploadShare(): Promise<boolean> {
    if (!this.securityContext) {
      return false;
    }
    const ips = this.refreshLocalIps();
    if (ips.length === 0) {
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, '未检测到局域网 IP，请先连接 Wi-Fi');
      return false;
    }

    const activePin = this.settings.pin.trim().length > 0 ? this.settings.pin.trim() : undefined;
    try {
      await localsendNative.startServer(
        {
          port: this.settings.port,
          alias: this.settings.alias,
          deviceModel: this.getDeviceModel(),
          deviceType: 'mobile',
          fingerprint: this.securityContext.certificateHash,
          https: false,
          pin: activePin,
          verifyChecksums: true,
          webMode: 'upload'
        },
        (eventJson: string) => {
          this.handleServerEvent(eventJson);
        }
      );
      AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, true);
      AppStorage.setOrCreate<WebShareState>(STORAGE_WEB_SHARE_STATE, {
        active: true,
        mode: 'upload',
        url: `http://${ips[0]}:${this.settings.port}`,
        fileCount: 0
      });
      return true;
    } catch (err) {
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `启动网页接收失败: ${String(err)}`);
      return false;
    }
  }

  async stopWebShare(): Promise<void> {
    this.cleanWebShareCache();
    AppStorage.setOrCreate<WebShareState>(STORAGE_WEB_SHARE_STATE, {
      active: false,
      mode: 'disabled',
      url: '',
      fileCount: 0
    });
    // Atomically restart the normal server without flashing serverRunning=false
    await this.startServices();
  }

  private buildSharedUriItem(uri: string, preferredTitle?: string): PendingSendFile {
    let size = 0;
    try {
      const f = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      size = fileIo.statSync(f.fd).size;
      fileIo.closeSync(f.fd);
    } catch (_e) {
      size = 0;
    }
    const uriTail = decodeURIComponent(uri.split('/').pop() ?? `shared_${Date.now()}`);
    let fileName = uriTail;
    if (preferredTitle && preferredTitle.trim().length > 0) {
      const cleanTitle = preferredTitle.trim();
      const dotIdx = uriTail.lastIndexOf('.');
      const uriExt = dotIdx > 0 ? uriTail.substring(dotIdx) : '';
      fileName = cleanTitle.includes('.') || uriExt.length === 0 ? cleanTitle : `${cleanTitle}${uriExt}`;
    }
    return {
      id: `share_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`,
      fileName,
      size,
      fileType: inferMimeType(fileName),
      uri
    };
  }

  async handleIncomingShareWant(want: Want): Promise<void> {
    const sharedItems: PendingSendFile[] = [];

    // 1. Primary HarmonyOS NEXT Share Kit extraction (Gallery, Files, Browser, Notes)
    try {
      const sharedData: systemShare.SharedData = await systemShare.getSharedData(want);
      const records: systemShare.SharedRecord[] = sharedData.getRecords();
      for (const record of records) {
        if (record.uri && record.uri.length > 0) {
          sharedItems.push(this.buildSharedUriItem(record.uri, record.title));
        } else if (record.content && record.content.trim().length > 0) {
          const text = record.content.trim();
          sharedItems.push({
            id: `share_txt_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`,
            fileName: `shared_text_${Date.now()}.txt`,
            size: text.length,
            fileType: 'text/plain',
            textContent: text
          });
        }
      }
    } catch (_shareErr) {
      // Not a ShareKit payload (e.g. normal launcher start or raw Want URI); try fallbacks below.
    }

    // 2. Fallback: raw want.uri or ability.params.stream
    if (sharedItems.length === 0) {
      if (want.uri && want.uri.length > 0) {
        sharedItems.push(this.buildSharedUriItem(want.uri));
      } else if (want.parameters && want.parameters['ability.params.stream']) {
        const streamParam: Object = want.parameters['ability.params.stream'];
        if (typeof streamParam === 'string' && streamParam.length > 0) {
          sharedItems.push(this.buildSharedUriItem(streamParam));
        } else if (streamParam instanceof Array) {
          const uriList: string[] = streamParam as string[];
          for (const item of uriList) {
            if (typeof item === 'string' && item.length > 0) {
              sharedItems.push(this.buildSharedUriItem(item));
            }
          }
        }
      }
    }

    if (sharedItems.length > 0) {
      this.addPendingSendFiles(sharedItems);
      AppStorage.setOrCreate<number>(STORAGE_ACTIVE_TAB, 1);
      this.refreshNearbyDevices();
    }
  }

  async shareReceivedFile(context: common.UIAbilityContext, record: ReceivedRecord): Promise<void> {
    try {
      let shareData: systemShare.SharedData;
      if (record.textContent && record.textContent.length > 0) {
        shareData = new systemShare.SharedData({
          utd: utd.UniformDataType.PLAIN_TEXT,
          content: record.textContent,
          title: record.fileName
        });
      } else {
        const uriStr = fileUri.getUriFromPath(record.savedPath);
        const dotIdx = record.fileName.lastIndexOf('.');
        const ext = dotIdx >= 0 ? record.fileName.substring(dotIdx).toLowerCase() : '';
        let resolvedUtd: string = utd.UniformDataType.FILE;
        if (ext.length > 0) {
          try {
            const candidate = utd.getUniformDataTypeByFilenameExtension(ext);
            if (candidate && candidate.length > 0) {
              resolvedUtd = candidate;
            }
          } catch (_utdErr) {
            resolvedUtd = utd.UniformDataType.FILE;
          }
        }
        shareData = new systemShare.SharedData({
          utd: resolvedUtd,
          uri: uriStr,
          title: record.fileName
        });
      }

      const controller = new systemShare.ShareController(shareData);
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'shareReceivedFile failed: %{public}s', String(err));
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `调起系统分享失败: ${String(err)}`);
    }
  }

  async saveReceivedToGallery(context: common.UIAbilityContext, record: ReceivedRecord): Promise<boolean> {
    const mediaKind = isMediaFile(record.fileName);
    if (!mediaKind) {
      return false;
    }
    try {
      const srcUri = fileUri.getUriFromPath(record.savedPath);
      const dotIdx = record.fileName.lastIndexOf('.');
      const stem = dotIdx > 0 ? record.fileName.substring(0, dotIdx) : `LocalSend_${Date.now()}`;
      const ext = dotIdx > 0 ? record.fileName.substring(dotIdx + 1).toLowerCase() : (mediaKind === 'video' ? 'mp4' : 'jpg');
      const phHelper = photoAccessHelper.getPhotoAccessHelper(context);
      const configs: Array<photoAccessHelper.PhotoCreationConfig> = [
        {
          title: stem,
          fileNameExtension: ext,
          photoType: mediaKind === 'video' ? photoAccessHelper.PhotoType.VIDEO : photoAccessHelper.PhotoType.IMAGE,
          subtype: photoAccessHelper.PhotoSubtype.DEFAULT
        }
      ];
      const destUris: Array<string> = await phHelper.showAssetsCreationDialog([srcUri], configs);
      if (!destUris || destUris.length === 0) {
        return false;
      }
      const destFile = fileIo.openSync(destUris[0], fileIo.OpenMode.READ_WRITE);
      try {
        fileIo.copyFileSync(record.savedPath, destFile.fd);
      } finally {
        fileIo.closeSync(destFile.fd);
      }
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'saveReceivedToGallery failed: %{public}s', String(err));
      return false;
    }
  }

  async exportReceivedFile(context: common.UIAbilityContext, record: ReceivedRecord): Promise<boolean> {
    try {
      const docPicker = new picker.DocumentViewPicker(context);
      const saveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [record.fileName];
      const uris: string[] = await docPicker.save(saveOptions);
      if (!uris || uris.length === 0) {
        return false;
      }
      const destFile = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.copyFileSync(record.savedPath, destFile.fd);
      } finally {
        fileIo.closeSync(destFile.fd);
      }
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'exportReceivedFile failed: %{public}s', String(err));
      return false;
    }
  }

  // ---- Discovery & Server Event Handling ----

  private handleDiscoveryEvent(eventJson: string): void {
    try {
      const ev = JSON.parse(eventJson) as RawDiscoveryEvent;
      if (ev.type === 'device' && ev.device) {
        const d = ev.device;
        if (this.securityContext && d.fingerprint === this.securityContext.certificateHash) {
          return;
        }
        const peer: PeerDevice = {
          alias: d.alias,
          version: d.version,
          deviceModel: d.deviceModel ?? '',
          deviceType: d.deviceType ?? 'desktop',
          fingerprint: d.fingerprint,
          ip: d.ip,
          port: d.port,
          protocol: d.protocol,
          download: d.download
        };
        this.peersMap.set(peer.fingerprint, peer);
        this.publishPeers();
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'handleDiscoveryEvent parse error: %{public}s', String(err));
    }
  }

  private handleServerEvent(eventJson: string): void {
    try {
      const ev = JSON.parse(eventJson) as RawServerEvent;
      if (ev.type === 'register' && ev.fingerprint && ev.ip) {
        localsendNative.observeInboundDevice({
          alias: ev.alias ?? 'Unknown',
          version: ev.version ?? '2.2',
          deviceModel: ev.deviceModel,
          deviceType: ev.deviceType,
          fingerprint: ev.fingerprint,
          host: ev.ip,
          port: ev.port ?? 53317,
          protocol: ev.protocol ?? 'https',
          download: ev.download ?? false
        }).catch(() => {});
        return;
      }

      if (ev.type === 'prepareUpload' && ev.sessionId && ev.files) {
        const fileList: IncomingFileInfo[] = [];
        const keys = Object.keys(ev.files);
        for (const key of keys) {
          const dto = ev.files[key];
          if (dto) {
            fileList.push({
              id: dto.id,
              fileName: dto.fileName,
              size: dto.size,
              fileType: dto.fileType,
              preview: dto.preview
            });
          }
        }

        const req: IncomingRequest = {
          sessionId: ev.sessionId,
          ip: ev.ip ?? '',
          senderAlias: ev.senderAlias ?? '未知设备',
          senderModel: ev.senderModel ?? '',
          files: fileList
        };

        if (this.settings.quickSave) {
          this.acceptIncomingRequest(req);
        } else {
          AppStorage.setOrCreate<IncomingRequest | null>(STORAGE_INCOMING_REQ, req);
        }
        return;
      }

      if (ev.type === 'prepareUploadAborted') {
        const current = AppStorage.get<IncomingRequest | null>(STORAGE_INCOMING_REQ);
        if (current && current.sessionId === ev.sessionId) {
          AppStorage.setOrCreate<IncomingRequest | null>(STORAGE_INCOMING_REQ, null);
        }
        return;
      }

      if (ev.type === 'fileUpload' && ev.sessionId && ev.fileId && ev.file) {
        this.handleIncomingFileUpload(ev.sessionId, ev.fileId, ev.file);
        return;
      }

      if (ev.type === 'sessionEnd') {
        this.updateProgress({
          active: false,
          direction: 'receive',
          peerAlias: this.activeReceiveSender,
          currentFileName: '',
          completedFiles: this.activeReceiveCompletedFiles,
          totalFiles: this.activeReceiveTotalFiles,
          progress: 100,
          speedText: '',
          statusMessage: ev.reason === 'completed' ? '接收完成' : `会话结束 (${ev.reason ?? ''})`
        });
        this.activeReceiveFiles.clear();
        return;
      }

      if (ev.type === 'listenerFailed') {
        AppStorage.setOrCreate<boolean>(STORAGE_SERVER_RUNNING, false);
        AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `监听中断: ${ev.error ?? ''}`);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'handleServerEvent error: %{public}s', String(err));
    }
  }

  async acceptIncomingRequest(req: IncomingRequest, selectedIds?: string[]): Promise<void> {
    AppStorage.setOrCreate<IncomingRequest | null>(STORAGE_INCOMING_REQ, null);
    const chosenSet: Set<string> | null = selectedIds ? new Set<string>(selectedIds) : null;
    const acceptedIds: string[] = [];
    this.activeReceiveFiles.clear();
    for (const f of req.files) {
      if (!chosenSet || chosenSet.has(f.id)) {
        this.activeReceiveFiles.set(f.id, f);
        acceptedIds.push(f.id);
      }
    }

    if (acceptedIds.length === 0) {
      await this.declineIncomingRequest(req.sessionId);
      return;
    }

    this.activeReceiveSender = req.senderAlias;
    this.activeReceiveTotalFiles = acceptedIds.length;
    this.activeReceiveCompletedFiles = 0;

    this.updateProgress({
      active: true,
      direction: 'receive',
      peerAlias: req.senderAlias,
      currentFileName: req.files.length > 0 ? req.files[0].fileName : '',
      completedFiles: 0,
      totalFiles: acceptedIds.length,
      progress: 0,
      speedText: '',
      statusMessage: '正在接收...'
    });

    try {
      await localsendNative.respondPrepareUpload(req.sessionId, acceptedIds);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'respondPrepareUpload(accept) failed: %{public}s', String(err));
    }
  }

  async declineIncomingRequest(sessionId: string): Promise<void> {
    AppStorage.setOrCreate<IncomingRequest | null>(STORAGE_INCOMING_REQ, null);
    try {
      await localsendNative.respondPrepareUpload(sessionId, undefined);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'respondPrepareUpload(decline) failed: %{public}s', String(err));
    }
  }

  private sanitizeFileName(raw: string): string {
    const base = raw.split('/').pop() ?? raw;
    const cleaned = base.replace(/[\\/:*?"<>|]/g, '_').trim();
    return cleaned.length > 0 ? cleaned : `file_${Date.now()}`;
  }

  private buildUniqueSavePath(fileName: string): string {
    this.ensureDirExists(this.saveDir);
    const safeName = this.sanitizeFileName(fileName);
    let candidate = `${this.saveDir}/${safeName}`;
    try {
      if (!fileIo.accessSync(candidate)) {
        return candidate;
      }
    } catch (_err) {
      return candidate;
    }

    const dotIdx = safeName.lastIndexOf('.');
    const stem = dotIdx > 0 ? safeName.substring(0, dotIdx) : safeName;
    const ext = dotIdx > 0 ? safeName.substring(dotIdx) : '';
    candidate = `${this.saveDir}/${stem}_${Date.now()}${ext}`;
    return candidate;
  }

  private handleIncomingFileUpload(sessionId: string, fileId: string, file: RawFileDto): void {
    const savePath = this.buildUniqueSavePath(file.fileName);
    const info = this.activeReceiveFiles.get(fileId);
    const startTimeMs = Date.now();

    this.updateProgress({
      active: true,
      direction: 'receive',
      peerAlias: this.activeReceiveSender,
      currentFileName: file.fileName,
      completedFiles: this.activeReceiveCompletedFiles,
      totalFiles: this.activeReceiveTotalFiles,
      progress: 0,
      speedText: '',
      statusMessage: `正在接收 ${file.fileName}`
    });

    localsendNative.respondFileUpload(
      sessionId,
      fileId,
      savePath,
      file.size,
      (ratio: number) => {
        const elapsedSec = Math.max((Date.now() - startTimeMs) / 1000, 0.05);
        const speedText = formatSpeed((ratio * file.size) / elapsedSec);
        this.updateProgress({
          active: true,
          direction: 'receive',
          peerAlias: this.activeReceiveSender,
          currentFileName: file.fileName,
          completedFiles: this.activeReceiveCompletedFiles,
          totalFiles: this.activeReceiveTotalFiles,
          progress: Math.round(ratio * 100),
          speedText,
          statusMessage: `正在接收 ${file.fileName}`
        });
      }
    ).then(() => {
      this.activeReceiveCompletedFiles += 1;
      const record: ReceivedRecord = {
        id: `${sessionId}_${fileId}`,
        fileName: file.fileName,
        size: file.size,
        senderAlias: this.activeReceiveSender,
        savedPath: savePath,
        textContent: info?.preview,
        timestamp: Date.now()
      };
      this.receivedHistory = [record, ...this.receivedHistory];
      AppStorage.setOrCreate<ReceivedRecord[]>(STORAGE_RECEIVED_LIST, this.receivedHistory);
      this.settingsService.saveReceivedHistory(this.receivedHistory);
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'respondFileUpload failed: %{public}s', String(err));
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `接收失败: ${file.fileName}`);
    });
  }

  async sendFilesToPeer(peer: PeerDevice, files: PendingSendFile[], pin?: string): Promise<void> {
    if (!this.securityContext || files.length === 0) {
      return;
    }

    const sendItems: SendFileItem[] = [];
    const openedFds: number[] = [];

    try {
      for (const f of files) {
        if (f.textContent !== undefined) {
          sendItems.push({
            id: f.id,
            fileName: f.fileName,
            size: f.size,
            fileType: f.fileType,
            textContent: f.textContent
          });
        } else if (f.uri) {
          const opened = fileIo.openSync(f.uri, fileIo.OpenMode.READ_ONLY);
          openedFds.push(opened.fd);
          const stat = fileIo.statSync(opened.fd);
          sendItems.push({
            id: f.id,
            fileName: f.fileName,
            size: stat.size,
            fileType: f.fileType,
            fd: opened.fd
          });
        }
      }
    } catch (err) {
      for (const fd of openedFds) {
        try {
          fileIo.closeSync(fd);
        } catch (_closeErr) {
          // ignore
        }
      }
      AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `读取待发文件失败: ${String(err)}`);
      return;
    }

    let completed = 0;
    const total = sendItems.length;
    let activeFileId = '';
    let activeFileStartMs = Date.now();
    this.updateProgress({
      active: true,
      direction: 'send',
      peerAlias: peer.alias,
      currentFileName: sendItems[0].fileName,
      completedFiles: 0,
      totalFiles: total,
      progress: 0,
      speedText: '',
      statusMessage: `等待 ${peer.alias} 接受...`
    });

    try {
      await localsendNative.sendTransfer(
        {
          targetIp: peer.ip,
          targetPort: peer.port,
          targetProtocol: peer.protocol,
          targetFingerprint: peer.fingerprint,
          pin: pin && pin.trim().length > 0 ? pin.trim() : undefined,
          selfAlias: this.settings.alias,
          selfModel: this.getDeviceModel(),
          selfType: 'mobile',
          selfFingerprint: this.securityContext.certificateHash,
          selfPort: this.settings.port,
          selfProtocol: this.settings.https ? 'https' : 'http',
          certPem: this.securityContext.certificate,
          privateKeyPem: this.securityContext.privateKey,
          files: sendItems
        },
        (eventJson: string) => {
          try {
            const ev = JSON.parse(eventJson) as RawSendEvent;
            if (ev.type === 'fileProgress' && ev.progress !== undefined) {
              const fid = ev.fileId ?? '';
              if (fid !== activeFileId) {
                activeFileId = fid;
                activeFileStartMs = Date.now();
              }
              const itemSize = this.findFileSize(sendItems, fid);
              const elapsedSec = Math.max((Date.now() - activeFileStartMs) / 1000, 0.05);
              const speedText = formatSpeed((ev.progress * itemSize) / elapsedSec);
              this.updateProgress({
                active: true,
                direction: 'send',
                peerAlias: peer.alias,
                currentFileName: this.findFileName(sendItems, ev.fileId),
                completedFiles: completed,
                totalFiles: total,
                progress: Math.round(ev.progress * 100),
                speedText,
                statusMessage: `正在发送给 ${peer.alias}...`
              });
            } else if (ev.type === 'fileDone') {
              completed += 1;
            }
          } catch (_e) {
            // ignore
          }
        }
      );

      this.updateProgress({
        active: false,
        direction: 'send',
        peerAlias: peer.alias,
        currentFileName: '',
        completedFiles: total,
        totalFiles: total,
        progress: 100,
        speedText: '',
        statusMessage: `已发送给 ${peer.alias}`
      });
    } catch (err) {
      const errStr = String(err);
      this.updateProgress({
        active: false,
        direction: 'send',
        peerAlias: peer.alias,
        currentFileName: '',
        completedFiles: completed,
        totalFiles: total,
        progress: 0,
        speedText: '',
        statusMessage: `发送失败`
      });

      if (errStr.includes('401')) {
        // Peer requires PIN — trigger PIN input sheet
        AppStorage.setOrCreate<PinPromptRequest | null>(STORAGE_PIN_PROMPT, {
          peer,
          files
        });
      } else {
        AppStorage.setOrCreate<string>(STORAGE_ERROR_MSG, `发送失败: ${errStr}`);
      }
    }
  }

  async cancelCurrentSend(): Promise<void> {
    try {
      await localsendNative.cancelTransfer();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'cancelTransfer failed: %{public}s', String(err));
    }
  }

  private findFileName(items: SendFileItem[], fileId?: string): string {
    if (!fileId) {
      return '';
    }
    for (const item of items) {
      if (item.id === fileId) {
        return item.fileName;
      }
    }
    return '';
  }

  private findFileSize(items: SendFileItem[], fileId?: string): number {
    if (!fileId) {
      return 0;
    }
    for (const item of items) {
      if (item.id === fileId) {
        return item.size;
      }
    }
    return 0;
  }

  private updateProgress(state: TransferProgressState): void {
    this.setKeepScreenOn(state.active);
    AppStorage.setOrCreate<TransferProgressState>(STORAGE_TRANSFER_PROGRESS, state);
    this.liveViewService.syncProgress(state).catch(() => {});
  }
}
