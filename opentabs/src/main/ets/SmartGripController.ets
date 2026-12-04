import { motion } from '@kit.MultimodalAwarenessKit';

export const SMART_GRIP_DEBOUNCE_MS: number = 260;
export const HOLDING_HAND_NOT_HELD: number = 0;
export const HOLDING_HAND_LEFT: number = 1;
export const HOLDING_HAND_RIGHT: number = 2;
export const HOLDING_HAND_BOTH: number = 3;
export const HOLDING_HAND_UNKNOWN: number = 16;

export function resolveHoldingHandTarget(status: number): boolean | null {
  if (status === HOLDING_HAND_LEFT) {
    return false;
  }
  if (status === HOLDING_HAND_RIGHT) {
    return true;
  }
  return null;
}

export class SmartGripController {
  private subscribed: boolean = false;
  private timer: number = -1;
  private onSideChanged?: (onRight: boolean) => void;

  private readonly listener = (status: motion.HoldingHandStatus): void => {
    if (this.onSideChanged === undefined) {
      return;
    }
    this.cancelPendingChange();
    const targetRight: boolean | null = resolveHoldingHandTarget(status);
    if (targetRight === null) {
      return;
    }
    this.timer = setTimeout((): void => {
      this.timer = -1;
      this.onSideChanged?.(targetRight);
    }, SMART_GRIP_DEBOUNCE_MS);
  };

  start(onSideChanged: (onRight: boolean) => void): boolean {
    if (this.subscribed) {
      this.onSideChanged = onSideChanged;
      return true;
    }
    if (!canIUse('SystemCapability.MultimodalAwareness.Motion')) {
      return false;
    }
    this.onSideChanged = onSideChanged;
    try {
      motion.on('holdingHandChanged', this.listener);
      this.subscribed = true;
      return true;
    } catch (error) {
      this.stop();
      console.warn(String(error));
      return false;
    }
  }

  stop(): void {
    this.cancelPendingChange();
    this.onSideChanged = undefined;
    if (this.subscribed) {
      this.subscribed = false;
      try {
        motion.off('holdingHandChanged', this.listener);
      } catch (error) {
        console.warn(String(error));
      }
    }
  }

  private cancelPendingChange(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }
}
