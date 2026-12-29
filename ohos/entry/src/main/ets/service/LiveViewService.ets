import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { liveViewManager } from '@kit.LiveViewKit';
import { TransferProgressState } from '../model/Types';

const TAG = 'LiveViewService';
const DOMAIN = 0x0001;
const LIVE_VIEW_ID = 53317;
const CAPSULE_ICON = 'localsend_capsule.png';

export class LiveViewService {
  private context: common.UIAbilityContext | null = null;
  private active: boolean = false;
  private sequence: number = 0;
  private lastUpdateMs: number = 0;
  private lastProgress: number = -1;
  private unavailable: boolean = false;

  init(context: common.UIAbilityContext): void {
    this.context = context;
  }

  async syncProgress(state: TransferProgressState): Promise<void> {
    if (this.unavailable) {
      return;
    }

    if (state.active) {
      if (!this.active) {
        await this.start(state);
      } else {
        const now = Date.now();
        if (
          state.progress !== this.lastProgress &&
          (now - this.lastUpdateMs >= 300 || state.progress >= 100)
        ) {
          await this.update(state);
        }
      }
    } else if (this.active) {
      await this.stop(state);
    }
  }

  private async buildClickAction(): Promise<WantAgent | undefined> {
    if (!this.context) {
      return undefined;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: this.context.abilityInfo.bundleName,
            abilityName: this.context.abilityInfo.name
          }
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      return await wantAgent.getWantAgent(info);
    } catch (_err) {
      return undefined;
    }
  }

  private async buildLiveView(state: TransferProgressState, finished: boolean): Promise<liveViewManager.LiveView> {
    const isSend = state.direction === 'send';
    const title = finished
      ? (state.statusMessage || (isSend ? '发送完成' : '接收完成'))
      : (isSend ? `正在发送给 ${state.peerAlias}` : `正在接收来自 ${state.peerAlias}`);

    const detailPrefix = state.currentFileName
      ? `${state.currentFileName} (${state.completedFiles}/${state.totalFiles}) · `
      : `${state.completedFiles}/${state.totalFiles} · `;
    const speedPart = state.speedText ? ` · ${state.speedText}` : '';
    const capsuleTitle = finished ? '已完成' : `${state.progress}%`;
    const capsuleContent = finished
      ? (isSend ? '已发送' : '已接收')
      : (state.speedText || `${state.completedFiles}/${state.totalFiles}`);

    const clickAction = await this.buildClickAction();

    const liveView: liveViewManager.LiveView = {
      id: LIVE_VIEW_ID,
      event: 'DELIVERY',
      sequence: this.sequence,
      isMute: true,
      liveViewData: {
        primary: {
          title,
          content: [
            { text: detailPrefix },
            { text: `${state.progress}%${speedPart}`, textColor: '#FF0A59F7' }
          ],
          keepTime: finished ? 5 : 15,
          clickAction,
          layoutData: {
            layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
            progress: Math.max(0, Math.min(100, state.progress)),
            color: '#FF0A59F7',
            backgroundColor: '#330A59F7',
            indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_OVERLAY,
            lineType: liveViewManager.LineType.LINE_TYPE_NORMAL_SOLID_LINE
          }
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
          status: 1,
          icon: CAPSULE_ICON,
          backgroundColor: '#FF0A59F7',
          title: capsuleTitle,
          content: capsuleContent
        }
      }
    };
    return liveView;
  }

  private async start(state: TransferProgressState): Promise<void> {
    try {
      const enabled = await liveViewManager.isLiveViewEnabled();
      if (!enabled) {
        hilog.info(DOMAIN, TAG, 'Live View is disabled on device');
        return;
      }
      this.sequence += 1;
      const view = await this.buildLiveView(state, false);
      await liveViewManager.startLiveView(view);
      this.active = true;
      this.lastUpdateMs = Date.now();
      this.lastProgress = state.progress;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'startLiveView failed (may require AGC LiveView entitlement): %{public}s', String(err));
      this.active = false;
    }
  }

  private async update(state: TransferProgressState): Promise<void> {
    try {
      this.sequence += 1;
      const view = await this.buildLiveView(state, false);
      await liveViewManager.updateLiveView(view);
      this.lastUpdateMs = Date.now();
      this.lastProgress = state.progress;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'updateLiveView failed: %{public}s', String(err));
    }
  }

  private async stop(state: TransferProgressState): Promise<void> {
    this.active = false;
    this.lastProgress = -1;
    try {
      this.sequence += 1;
      const view = await this.buildLiveView(state, true);
      await liveViewManager.stopLiveView(view);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'stopLiveView failed: %{public}s', String(err));
    }
  }
}
