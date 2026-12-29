export interface SecurityContext {
  privateKey: string;
  publicKey: string;
  certificate: string;
  certificateHash: string;
}

export interface WebShareFile {
  id: string;
  fileName: string;
  size: number;
  fileType: string;
  path?: string;
  textContent?: string;
}

export interface ServerConfig {
  port: number;
  alias: string;
  deviceModel?: string;
  deviceType?: string;
  fingerprint: string;
  https: boolean;
  certPem?: string;
  privateKeyPem?: string;
  pin?: string;
  verifyChecksums?: boolean;
  webMode?: string;
  webFiles?: Array<WebShareFile>;
  webPin?: string;
}

export interface OhosDiscoveryConfig {
  multicastGroup?: string;
  port: number;
  alias: string;
  deviceModel?: string;
  deviceType?: string;
  fingerprint: string;
  protocol: string;
  certPem: string;
  privateKeyPem: string;
  timeoutMs?: number;
}

export interface InboundDeviceInput {
  alias: string;
  version: string;
  deviceModel?: string;
  deviceType?: string;
  fingerprint: string;
  host: string;
  port: number;
  protocol: string;
  download: boolean;
}

export interface SendFileItem {
  id: string;
  fileName: string;
  size: number;
  fileType: string;
  path?: string;
  fd?: number;
  textContent?: string;
}

export interface SendTransferRequest {
  targetIp: string;
  targetPort: number;
  targetProtocol: string;
  targetFingerprint: string;
  pin?: string;
  selfAlias: string;
  selfModel?: string;
  selfType?: string;
  selfFingerprint: string;
  selfPort: number;
  selfProtocol: string;
  certPem: string;
  privateKeyPem: string;
  files: SendFileItem[];
}

export function getLocalIpAddresses(): Array<string>;
export function generateSecurityContext(): SecurityContext;
export function startServer(config: ServerConfig, onEvent: (eventJson: string) => void): Promise<number>;
export function stopServer(): Promise<void>;
export function respondPrepareUpload(sessionId: string, acceptedFileIds?: Array<string>): Promise<void>;
export function respondFileUpload(
  sessionId: string,
  fileId: string,
  savePath: string,
  fileSize: number,
  onProgress?: (progress: number) => void
): Promise<void>;
export function startDiscovery(config: OhosDiscoveryConfig, onEvent: (eventJson: string) => void): Promise<void>;
export function announceDiscovery(): Promise<void>;
export function scanSubnet(interfaceIp: string, port: number, protocol: string): Promise<void>;
export function observeInboundDevice(device: InboundDeviceInput): Promise<void>;
export function stopDiscovery(): Promise<void>;
export function sendTransfer(request: SendTransferRequest, onEvent: (eventJson: string) => void): Promise<string>;
export function cancelTransfer(sessionId?: string): Promise<void>;
