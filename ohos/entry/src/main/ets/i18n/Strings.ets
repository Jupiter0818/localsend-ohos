import { i18n } from '@kit.LocalizationKit';

export interface AppStrings {
  // Tabs
  tabReceive: string;
  tabSend: string;
  tabSettings: string;
  // Receive
  waitingToReceive: string;
  notRunning: string;
  retryStart: string;
  tapForDeviceInfo: string;
  quickSave: string;
  quickSaveDesc: string;
  webReceiveTitle: string;
  webReceiveDesc: string;
  openBtn: string;
  recentReceived: string;
  clearBtn: string;
  noReceivedTitle: string;
  noReceivedDesc: string;
  fromPrefix: string;
  copyBtn: string;
  shareBtn: string;
  saveBtn: string;
  saveToGalleryBtn: string;
  // Device info sheet
  deviceInfoTitle: string;
  deviceAliasLabel: string;
  deviceModelLabel: string;
  protocolVersionLabel: string;
  localIpLabel: string;
  certFingerprintLabel: string;
  refreshNetworkBtn: string;
  // Send
  fileTile: string;
  fileTileSub: string;
  galleryTile: string;
  galleryTileSub: string;
  textTile: string;
  textTileSub: string;
  pendingSend: string;
  shareViaLinkBtn: string;
  nearbyDevices: string;
  scanningText: string;
  tapToSendHint: string;
  noPeersTitle: string;
  noPeersDesc: string;
  sendBtn: string;
  // Settings
  appearanceSection: string;
  themeSystem: string;
  themeLight: string;
  themeDark: string;
  languageSection: string;
  langSystem: string;
  networkSection: string;
  aliasLabel: string;
  randomAliasBtn: string;
  portLabel: string;
  pinLabel: string;
  pinHint: string;
  httpsLabel: string;
  httpsDesc: string;
  saveAndRestartBtn: string;
  restartingBtn: string;
  storageSection: string;
  saveDirLabel: string;
  coreProtocolLabel: string;
  // Common / Sheets
  cancelBtn: string;
  declineBtn: string;
  acceptBtn: string;
  copyLinkBtn: string;
  stopShareBtn: string;
  incomingTitle: string;
  webShareDownloadTitle: string;
  webShareUploadTitle: string;
}

const ZH: AppStrings = {
  tabReceive: '接收',
  tabSend: '发送',
  tabSettings: '设置',
  waitingToReceive: '等待接收',
  notRunning: '未运行',
  retryStart: '重试启动服务',
  tapForDeviceInfo: '点击查看本机详情与证书指纹',
  quickSave: '快速保存',
  quickSaveDesc: '自动接收局域网发来的文件，免确认',
  webReceiveTitle: '通过浏览器接收',
  webReceiveDesc: '生成二维码，对方免安装应用即可上传文件',
  openBtn: '开启',
  recentReceived: '最近接收',
  clearBtn: '清空',
  noReceivedTitle: '暂无接收记录',
  noReceivedDesc: '其他设备连接同一 Wi-Fi 后即可向本机发送文件',
  fromPrefix: '来自',
  copyBtn: '复制',
  shareBtn: '分享',
  saveBtn: '保存',
  saveToGalleryBtn: '存相册',
  deviceInfoTitle: '本机信息与网络诊断',
  deviceAliasLabel: '设备名称',
  deviceModelLabel: '设备型号',
  protocolVersionLabel: '协议版本',
  localIpLabel: '局域网 IP 地址',
  certFingerprintLabel: 'SHA-256 证书指纹',
  refreshNetworkBtn: '刷新网络并重新广播',
  fileTile: '文件',
  fileTileSub: '多选文档',
  galleryTile: '相册',
  galleryTileSub: '图片视频',
  textTile: '文本',
  textTileSub: '跨端快传',
  pendingSend: '待发送',
  shareViaLinkBtn: '链接分享',
  nearbyDevices: '附近与收藏设备',
  scanningText: '正在扫描...',
  tapToSendHint: '点击设备即可发送',
  noPeersTitle: '暂未发现附近设备',
  noPeersDesc: '请确认双方连接同一 Wi-Fi，可点右上角刷新扫描或点击 + 手动添加 IP',
  sendBtn: '发送',
  appearanceSection: '外观主题',
  themeSystem: '跟随系统',
  themeLight: '浅色',
  themeDark: '深色',
  languageSection: '语言 / Language',
  langSystem: '跟随系统',
  networkSection: '设备与网络',
  aliasLabel: '设备名称',
  randomAliasBtn: '随机生成',
  portLabel: '监听端口',
  pinLabel: '接收 PIN 码',
  pinHint: '留空表示无需 PIN 码',
  httpsLabel: 'HTTPS 加密传输',
  httpsDesc: '启用双向 TLS 证书校验',
  saveAndRestartBtn: '保存并重启服务',
  restartingBtn: '正在重启服务...',
  storageSection: '存储与关于',
  saveDirLabel: '接收文件目录',
  coreProtocolLabel: '内核协议',
  cancelBtn: '取消',
  declineBtn: '拒绝',
  acceptBtn: '接收',
  copyLinkBtn: '复制链接',
  stopShareBtn: '停止分享',
  incomingTitle: '收到传输请求',
  webShareDownloadTitle: '通过链接分享',
  webShareUploadTitle: '通过浏览器接收'
};

const EN: AppStrings = {
  tabReceive: 'Receive',
  tabSend: 'Send',
  tabSettings: 'Settings',
  waitingToReceive: 'Ready',
  notRunning: 'Stopped',
  retryStart: 'Retry Server',
  tapForDeviceInfo: 'Tap for device info & certificate fingerprint',
  quickSave: 'Quick Save',
  quickSaveDesc: 'Auto-accept incoming LAN files without prompt',
  webReceiveTitle: 'Receive via Browser',
  webReceiveDesc: 'Show QR code so browsers can upload without installing app',
  openBtn: 'Start',
  recentReceived: 'Recent Received',
  clearBtn: 'Clear',
  noReceivedTitle: 'No received files yet',
  noReceivedDesc: 'Connect another device to the same Wi-Fi to send files here',
  fromPrefix: 'From',
  copyBtn: 'Copy',
  shareBtn: 'Share',
  saveBtn: 'Save',
  saveToGalleryBtn: 'Gallery',
  deviceInfoTitle: 'Device Info & Diagnostics',
  deviceAliasLabel: 'Device Alias',
  deviceModelLabel: 'Device Model',
  protocolVersionLabel: 'Protocol Version',
  localIpLabel: 'Local IP Addresses',
  certFingerprintLabel: 'SHA-256 Fingerprint',
  refreshNetworkBtn: 'Refresh Network & Re-announce',
  fileTile: 'Files',
  fileTileSub: 'Documents',
  galleryTile: 'Gallery',
  galleryTileSub: 'Photos & Video',
  textTile: 'Text',
  textTileSub: 'Clipboard',
  pendingSend: 'Selection',
  shareViaLinkBtn: 'Share Link',
  nearbyDevices: 'Nearby & Favorites',
  scanningText: 'Scanning...',
  tapToSendHint: 'Tap a device to send',
  noPeersTitle: 'No nearby devices found',
  noPeersDesc: 'Make sure both devices share the same Wi-Fi, tap refresh or + to add by IP',
  sendBtn: 'Send',
  appearanceSection: 'Appearance',
  themeSystem: 'System',
  themeLight: 'Light',
  themeDark: 'Dark',
  languageSection: 'Language / 语言',
  langSystem: 'System',
  networkSection: 'Device & Network',
  aliasLabel: 'Device Alias',
  randomAliasBtn: 'Random',
  portLabel: 'Port',
  pinLabel: 'Receive PIN',
  pinHint: 'Leave empty to disable PIN',
  httpsLabel: 'HTTPS Encryption',
  httpsDesc: 'Mutual TLS certificate verification',
  saveAndRestartBtn: 'Save & Restart Server',
  restartingBtn: 'Restarting...',
  storageSection: 'Storage & About',
  saveDirLabel: 'Save Directory',
  coreProtocolLabel: 'Core Protocol',
  cancelBtn: 'Cancel',
  declineBtn: 'Decline',
  acceptBtn: 'Accept',
  copyLinkBtn: 'Copy Link',
  stopShareBtn: 'Stop Sharing',
  incomingTitle: 'Incoming Transfer',
  webShareDownloadTitle: 'Share via Link',
  webShareUploadTitle: 'Receive via Browser'
};

export function resolveEffectiveLanguage(setting: string): string {
  if (setting === 'zh' || setting === 'en') {
    return setting;
  }
  try {
    const sysLang = i18n.System.getSystemLanguage();
    return sysLang.toLowerCase().startsWith('zh') ? 'zh' : 'en';
  } catch (_err) {
    return 'zh';
  }
}

export function getStrings(setting: string): AppStrings {
  return resolveEffectiveLanguage(setting) === 'en' ? EN : ZH;
}
