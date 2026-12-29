export interface AppSettings {
  alias: string;
  port: number;
  https: boolean;
  quickSave: boolean;
  themeMode: string; // 'system' | 'light' | 'dark'
  pin: string; // empty string means no PIN required
  language: string; // 'system' | 'zh' | 'en'
}

export interface StoredSecurityContext {
  privateKey: string;
  publicKey: string;
  certificate: string;
  certificateHash: string;
}

export interface PeerDevice {
  alias: string;
  version: string;
  deviceModel: string;
  deviceType: string;
  fingerprint: string;
  ip: string;
  port: number;
  protocol: string;
  download: boolean;
  isFavorite?: boolean;
  isManual?: boolean;
}

export interface IncomingFileInfo {
  id: string;
  fileName: string;
  size: number;
  fileType: string;
  preview?: string;
}

export interface IncomingRequest {
  sessionId: string;
  ip: string;
  senderAlias: string;
  senderModel: string;
  files: IncomingFileInfo[];
}

export interface ReceivedRecord {
  id: string;
  fileName: string;
  size: number;
  senderAlias: string;
  savedPath: string;
  textContent?: string;
  timestamp: number;
}

export interface PendingSendFile {
  id: string;
  fileName: string;
  size: number;
  fileType: string;
  uri?: string;
  textContent?: string;
}

export interface TransferProgressState {
  active: boolean;
  direction: string; // 'send' | 'receive'
  peerAlias: string;
  currentFileName: string;
  completedFiles: number;
  totalFiles: number;
  progress: number; // 0..100
  speedText: string; // e.g. '42.5 MB/s'
  statusMessage: string;
}

export interface WebShareState {
  active: boolean;
  mode: string; // 'disabled' | 'download' | 'upload'
  url: string;
  fileCount: number;
}

export interface PinPromptRequest {
  peer: PeerDevice;
  files: PendingSendFile[];
}

export function formatBytes(bytes: number): string {
  if (bytes < 1024) {
    return `${bytes} B`;
  }
  if (bytes < 1024 * 1024) {
    return `${(bytes / 1024).toFixed(1)} KB`;
  }
  if (bytes < 1024 * 1024 * 1024) {
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }
  return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
}

export function formatSpeed(bytesPerSec: number): string {
  if (bytesPerSec <= 0) {
    return '';
  }
  return `${formatBytes(Math.round(bytesPerSec))}/s`;
}

export function isMediaFile(fileName: string): string {
  const lower = fileName.toLowerCase();
  if (
    lower.endsWith('.jpg') ||
    lower.endsWith('.jpeg') ||
    lower.endsWith('.png') ||
    lower.endsWith('.webp') ||
    lower.endsWith('.gif') ||
    lower.endsWith('.heic') ||
    lower.endsWith('.heif') ||
    lower.endsWith('.bmp')
  ) {
    return 'image';
  }
  if (
    lower.endsWith('.mp4') ||
    lower.endsWith('.mov') ||
    lower.endsWith('.mkv') ||
    lower.endsWith('.avi') ||
    lower.endsWith('.webm')
  ) {
    return 'video';
  }
  return '';
}

export function formatFingerprint(fp: string): string {
  if (!fp || fp.length === 0) {
    return '--';
  }
  const chunks: string[] = [];
  for (let i = 0; i < fp.length; i += 4) {
    chunks.push(fp.substring(i, Math.min(i + 4, fp.length)));
  }
  return chunks.join(' ');
}

export function generateRandomAlias(): string {
  const adjectives: string[] = [
    'Swift', 'Bright', 'Calm', 'Clever', 'Fresh',
    'Gentle', 'Happy', 'Lucky', 'Smart', 'Sunny'
  ];
  const nouns: string[] = [
    'Apple', 'Bamboo', 'Cloud', 'Dolphin', 'Falcon',
    'Lotus', 'Mango', 'Orange', 'Panda', 'River'
  ];
  const adj = adjectives[Math.floor(Math.random() * adjectives.length)];
  const noun = nouns[Math.floor(Math.random() * nouns.length)];
  return `${adj} ${noun}`;
}

export function inferMimeType(fileName: string): string {
  const lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) {
    return 'image/png';
  }
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return 'image/jpeg';
  }
  if (lower.endsWith('.webp')) {
    return 'image/webp';
  }
  if (lower.endsWith('.gif')) {
    return 'image/gif';
  }
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) {
    return 'image/heic';
  }
  if (lower.endsWith('.mp4')) {
    return 'video/mp4';
  }
  if (lower.endsWith('.mov')) {
    return 'video/quicktime';
  }
  if (lower.endsWith('.mp3')) {
    return 'audio/mpeg';
  }
  if (lower.endsWith('.pdf')) {
    return 'application/pdf';
  }
  if (lower.endsWith('.zip')) {
    return 'application/zip';
  }
  if (lower.endsWith('.txt') || lower.endsWith('.md')) {
    return 'text/plain';
  }
  return 'application/octet-stream';
}
