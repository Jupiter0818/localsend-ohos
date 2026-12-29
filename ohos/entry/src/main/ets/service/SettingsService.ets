import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AppSettings, generateRandomAlias, PeerDevice, ReceivedRecord, StoredSecurityContext } from '../model/Types';
import localsendNative from 'liblocalsend_ohos.so';

const PREF_NAME = 'localsend_prefs';
const KEY_ALIAS = 'alias';
const KEY_PORT = 'port';
const KEY_HTTPS = 'https';
const KEY_QUICK_SAVE = 'quickSave';
const KEY_THEME_MODE = 'themeMode';
const KEY_PIN = 'pin';
const KEY_LANGUAGE = 'language';
const KEY_CERT = 'securityContext';
const KEY_FAVORITES = 'favorites';
const KEY_RECEIVED_HISTORY = 'receivedHistory';

export class SettingsService {
  private pref: preferences.Preferences | null = null;

  async init(context: common.UIAbilityContext): Promise<void> {
    this.pref = await preferences.getPreferences(context, PREF_NAME);
  }

  async loadSettings(): Promise<AppSettings> {
    if (!this.pref) {
      return {
        alias: generateRandomAlias(),
        port: 53317,
        https: true,
        quickSave: false,
        themeMode: 'system',
        pin: '',
        language: 'system'
      };
    }

    let alias = await this.pref.get(KEY_ALIAS, '') as string;
    if (!alias || alias.trim().length === 0) {
      alias = generateRandomAlias();
      await this.pref.put(KEY_ALIAS, alias);
      await this.pref.flush();
    }

    const port = await this.pref.get(KEY_PORT, 53317) as number;
    const https = await this.pref.get(KEY_HTTPS, true) as boolean;
    const quickSave = await this.pref.get(KEY_QUICK_SAVE, false) as boolean;
    const themeMode = await this.pref.get(KEY_THEME_MODE, 'system') as string;
    const pin = await this.pref.get(KEY_PIN, '') as string;
    const language = await this.pref.get(KEY_LANGUAGE, 'system') as string;

    return {
      alias,
      port,
      https,
      quickSave,
      themeMode,
      pin,
      language
    };
  }

  async saveSettings(settings: AppSettings): Promise<void> {
    if (!this.pref) {
      return;
    }
    await this.pref.put(KEY_ALIAS, settings.alias);
    await this.pref.put(KEY_PORT, settings.port);
    await this.pref.put(KEY_HTTPS, settings.https);
    await this.pref.put(KEY_QUICK_SAVE, settings.quickSave);
    await this.pref.put(KEY_THEME_MODE, settings.themeMode);
    await this.pref.put(KEY_PIN, settings.pin);
    await this.pref.put(KEY_LANGUAGE, settings.language);
    await this.pref.flush();
  }

  async loadFavorites(): Promise<PeerDevice[]> {
    if (!this.pref) {
      return [];
    }
    try {
      const raw = await this.pref.get(KEY_FAVORITES, '') as string;
      if (!raw || raw.length === 0) {
        return [];
      }
      const list = JSON.parse(raw) as PeerDevice[];
      return Array.isArray(list) ? list : [];
    } catch (_err) {
      return [];
    }
  }

  async saveFavorites(favorites: PeerDevice[]): Promise<void> {
    if (!this.pref) {
      return;
    }
    try {
      await this.pref.put(KEY_FAVORITES, JSON.stringify(favorites));
      await this.pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  async loadReceivedHistory(): Promise<ReceivedRecord[]> {
    if (!this.pref) {
      return [];
    }
    try {
      const raw = await this.pref.get(KEY_RECEIVED_HISTORY, '') as string;
      if (!raw || raw.length === 0) {
        return [];
      }
      const list = JSON.parse(raw) as ReceivedRecord[];
      return Array.isArray(list) ? list : [];
    } catch (_err) {
      return [];
    }
  }

  async saveReceivedHistory(records: ReceivedRecord[]): Promise<void> {
    if (!this.pref) {
      return;
    }
    try {
      // Keep latest 100 entries to stay lightweight
      const trimmed = records.slice(0, 100);
      await this.pref.put(KEY_RECEIVED_HISTORY, JSON.stringify(trimmed));
      await this.pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  async loadOrCreateSecurityContext(): Promise<StoredSecurityContext> {
    if (this.pref) {
      const raw = await this.pref.get(KEY_CERT, '') as string;
      if (raw && raw.length > 0) {
        try {
          const parsed = JSON.parse(raw) as StoredSecurityContext;
          if (parsed.certificate && parsed.privateKey && parsed.certificateHash) {
            return parsed;
          }
        } catch (_err) {
          // Fall through and regenerate.
        }
      }
    }

    const generated = localsendNative.generateSecurityContext();
    const ctx: StoredSecurityContext = {
      privateKey: generated.privateKey,
      publicKey: generated.publicKey,
      certificate: generated.certificate,
      certificateHash: generated.certificateHash
    };

    if (this.pref) {
      await this.pref.put(KEY_CERT, JSON.stringify(ctx));
      await this.pref.flush();
    }
    return ctx;
  }
}
