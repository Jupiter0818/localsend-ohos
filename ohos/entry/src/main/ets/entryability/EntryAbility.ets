import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import {
  LocalSendEngine,
  STORAGE_BOTTOM_SAFE_AREA,
  STORAGE_TOP_SAFE_AREA
} from '../service/LocalSendEngine';

const DOMAIN = 0x0001;
const TAG = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  private initialWant: Want | null = null;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'LocalSend EntryAbility onCreate');
    this.initialWant = want;
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setColorMode failed: %{public}s', String(err));
    }
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'LocalSend EntryAbility onNewWant');
    LocalSendEngine.getInstance().handleIncomingShareWant(want);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'LocalSend EntryAbility onDestroy');
    LocalSendEngine.getInstance().stopServices();
  }

  private updateSafeArea(mainWindow: window.Window): void {
    try {
      const uiContext = mainWindow.getUIContext();
      const statusArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topVp = uiContext.px2vp(statusArea.topRect.height);
      const bottomVp = uiContext.px2vp(navArea.bottomRect.height);
      AppStorage.setOrCreate<number>(STORAGE_TOP_SAFE_AREA, topVp);
      AppStorage.setOrCreate<number>(STORAGE_BOTTOM_SAFE_AREA, bottomVp);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'updateSafeArea failed: %{public}s', String(err));
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    LocalSendEngine.getInstance().init(this.context).then(() => {
      if (this.initialWant) {
        LocalSendEngine.getInstance().handleIncomingShareWant(this.initialWant);
        this.initialWant = null;
      }
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'LocalSendEngine init failed: %{public}s', String(err));
    });

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }

      try {
        const mainWindow = windowStage.getMainWindowSync();
        LocalSendEngine.getInstance().setMainWindow(mainWindow);
        mainWindow.setWindowLayoutFullScreen(true).then(() => {
          this.updateSafeArea(mainWindow);
        }).catch((fsErr: Error) => {
          hilog.warn(DOMAIN, TAG, 'setWindowLayoutFullScreen failed: %{public}s', String(fsErr));
        });

        mainWindow.on('avoidAreaChange', () => {
          this.updateSafeArea(mainWindow);
        });
      } catch (winErr) {
        hilog.warn(DOMAIN, TAG, 'Immersive window setup failed: %{public}s', String(winErr));
      }
    });
  }
}
