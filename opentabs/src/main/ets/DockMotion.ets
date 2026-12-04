export const DOCK_BAR_HEIGHT: number = 56;
export const DOCK_CAPSULE_INSET: number = 4;
const DOCK_INDICATOR_HEIGHT: number = 48;
const DOCK_INDICATOR_REST_INSET: number = 2;
const DOCK_TAP_MAX_MS: number = 320;
export const DOCK_DRAG_THRESHOLD_VP: number = 6;
const DOCK_DRAG_AXIS_RATIO: number = 1.25;

export const DOCK_PRESS_STIFFNESS: number = 300;
export const DOCK_PRESS_DAMPING: number = 22;
export const DOCK_RELEASE_STIFFNESS: number = 300;
export const DOCK_RELEASE_DAMPING: number = 18;
export const DOCK_SETTLE_STIFFNESS: number = 250;
export const DOCK_SETTLE_DAMPING: number = 22;

const DOCK_MIN_INDICATOR_WIDTH: number = 24;
const DOCK_BUTTON_EDGE_ALLOWANCE: number = 3;
const DOCK_FREE_EDGE_ALLOWANCE: number = 10;
const DOCK_VERTICAL_CANCEL_VP: number = 12;
const DOCK_VERTICAL_CANCEL_RATIO: number = 1.35;
const DOCK_DRAG_RELEASE_SLOP_Y: number = 24;

export interface DockIndicatorTransform {
  centerX: number;
  renderWidth: number;
  renderHeight: number;
  borderRadius: number;
  liftY: number;
  panelScaleX: number;
  panelScaleY: number;
  panelOffsetX: number;
  spotX: number;
}

export interface DockCapsulePalette {
  restFill: string;
  pressFill: string;
  borderStart: string;
  borderEnd: string;
  spotCenter: string;
  lensMaxOpacity: number;
  shadowColor: string;
  inactiveInk: string;
}

function clamp(value: number, lower: number, upper: number): number {
  return Math.min(upper, Math.max(lower, value));
}

function unitProgress(value: number): number {
  return Number.isNaN(value) ? 0 : clamp(value, 0, 1);
}

export function dockSlotWidth(capsuleWidth: number, count: number): number {
  if (!Number.isFinite(capsuleWidth) || capsuleWidth <= DOCK_CAPSULE_INSET * 2 ||
    !Number.isInteger(count) || count <= 0) {
    return 0;
  }
  return (capsuleWidth - DOCK_CAPSULE_INSET * 2) / count;
}

function dockRestIndicatorWidth(slotWidth: number): number {
  const width: number = Number.isFinite(slotWidth) ? slotWidth : 0;
  return Math.max(DOCK_MIN_INDICATOR_WIDTH, width - DOCK_INDICATOR_REST_INSET * 2);
}

export function dockSlotCenter(slotIndex: number, capsuleWidth: number, count: number): number {
  const slotWidth: number = dockSlotWidth(capsuleWidth, count);
  if (slotWidth === 0) {
    return 0;
  }
  const slot: number = Number.isNaN(slotIndex) ? 0 : clamp(slotIndex, -0.5, count - 0.5);
  return DOCK_CAPSULE_INSET + (slot + 0.5) * slotWidth;
}

export function dockSlotIndexFromX(x: number, capsuleWidth: number, count: number): number {
  if (!Number.isInteger(count) || count <= 0) {
    return -1;
  }
  const slotWidth: number = dockSlotWidth(capsuleWidth, count);
  if (slotWidth === 0 || Number.isNaN(x)) {
    return 0;
  }

  const boundary: number = Math.round((x - DOCK_CAPSULE_INSET) / slotWidth);
  const boundaryX: number = DOCK_CAPSULE_INSET + boundary * slotWidth;
  return clamp(x < boundaryX ? boundary - 1 : boundary, 0, count - 1);
}

export function computeDockTransform(capsuleWidth: number, count: number, indicatorSlot: number,
  pressProgress: number, velocityX: number, dragDx: number, buttonOnRight: boolean,
  reducedMotion: boolean = false): DockIndicatorTransform {
  const slotWidth: number = dockSlotWidth(capsuleWidth, count);
  const restWidth: number = dockRestIndicatorWidth(slotWidth);
  const leftLimit: number = buttonOnRight ? -DOCK_FREE_EDGE_ALLOWANCE : -DOCK_BUTTON_EDGE_ALLOWANCE;
  const rightLimit: number = capsuleWidth + (buttonOnRight ? DOCK_BUTTON_EDGE_ALLOWANCE : DOCK_FREE_EDGE_ALLOWANCE);
  if (slotWidth === 0 || restWidth > rightLimit - leftLimit) {
    return {
      centerX: 0, renderWidth: 0, renderHeight: 0, borderRadius: 0, liftY: 0,
      panelScaleX: 1, panelScaleY: 1, panelOffsetX: 0, spotX: 0
    };
  }

  const p: number = unitProgress(pressProgress);
  const u: number = reducedMotion ? 0 : unitProgress(Math.abs(velocityX) / 1500);
  const sxRaw: number = reducedMotion ? 1 + 0.24 * p : Math.min(1.44, (1 + 0.36 * p) / (1 - 0.10 * u));
  const scaleY: number = reducedMotion ? 1 + 0.42 * p : clamp((1 + 0.58 * p) * (1 - 0.08 * u), 1, 1.64);
  const desiredCenterX: number = dockSlotCenter(indicatorSlot, capsuleWidth, count);
  const halfWidth: number = restWidth / 2;

  const centerX: number = clamp(desiredCenterX, leftLimit + halfWidth, rightLimit - halfWidth);
  const edgeDistance: number = Math.min(centerX - leftLimit, rightLimit - centerX);
  const scaleX: number = Math.max(1, Math.min(sxRaw, edgeDistance / halfWidth));
  const renderWidth: number = restWidth * scaleX;
  const renderHeight: number = DOCK_INDICATOR_HEIGHT * scaleY;
  const dx: number = Number.isFinite(dragDx) ? dragDx : 0;
  const fullPress: boolean = !reducedMotion && p > 0;
  return {
    centerX: centerX,
    renderWidth: renderWidth,
    renderHeight: renderHeight,
    borderRadius: renderHeight / 2,
    liftY: 0,
    panelScaleX: fullPress ? 1 + Math.min(0.018, 4 / Math.max(1, capsuleWidth)) * p : 1,
    panelScaleY: fullPress ? 1 - 0.012 * p : 1,
    panelOffsetX: fullPress ? p * clamp(0.035 * dx, -3, 3) : 0,
    spotX: clamp(renderWidth / 2 + (desiredCenterX - centerX) + 0.12 * dx * scaleX, 0, renderWidth)
  };
}

export function dockProximityWeight(indicatorSlot: number, slotIndex: number, pressProgress: number): number {
  const t: number = unitProgress(1 - Math.abs(indicatorSlot - slotIndex));
  return unitProgress(pressProgress) * t * t * (3 - 2 * t);
}

export function dockIconScale(weight: number): number {
  return 1 + 0.18 * unitProgress(weight);
}

export function dockLabelScale(weight: number): number {
  return 1 + 0.10 * unitProgress(weight);
}

export function dockSpringInitialVelocity(velocityVpPerSec: number, currentX: number, targetX: number): number {
  const distance: number = targetX - currentX;
  if (!Number.isFinite(distance) || Math.abs(distance) < 1 || Number.isNaN(velocityVpPerSec)) {
    return 0;
  }
  return clamp(velocityVpPerSec / distance, -8, 8);
}

export function shouldLockDockDrag(dx: number, dy: number, count: number): boolean {
  return count > 1 && Math.abs(dx) >= DOCK_DRAG_THRESHOLD_VP && Math.abs(dx) > DOCK_DRAG_AXIS_RATIO * Math.abs(dy);
}

export function shouldCancelDockVertical(dx: number, dy: number, dragging: boolean = false): boolean {
  return !dragging && Math.abs(dy) >= DOCK_VERTICAL_CANCEL_VP && Math.abs(dy) > DOCK_VERTICAL_CANCEL_RATIO * Math.abs(dx);
}

export function dockReleaseSlot(x: number, y: number, capsuleWidth: number, count: number, downSlot: number,
  elapsedMs: number, dx: number, dy: number, dragging: boolean, cancelled: boolean): number {
  const slopY: number = dragging ? DOCK_DRAG_RELEASE_SLOP_Y : 0;
  if (cancelled || dockSlotWidth(capsuleWidth, count) === 0 || !Number.isFinite(x) || !Number.isFinite(y) ||
    x < 0 || x >= capsuleWidth || y < -slopY || y > DOCK_BAR_HEIGHT + slopY) {
    return -1;
  }
  const slot: number = dockSlotIndexFromX(x, capsuleWidth, count);
  if (dragging) {
    return slot;
  }
  return slot === downSlot && elapsedMs >= 0 && elapsedMs < DOCK_TAP_MAX_MS &&
    Math.hypot(dx, dy) < DOCK_DRAG_THRESHOLD_VP ? slot : -1;
}

export function resolveDockCapsulePalette(isDark: boolean): DockCapsulePalette {
  return {
    restFill: isDark ? '#08FFFFFF' : '#060E2038',
    pressFill: '#00000000',
    borderStart: isDark ? '#3DFFFFFF' : '#2EFFFFFF',
    borderEnd: isDark ? '#14FFFFFF' : '#140E2038',
    spotCenter: isDark ? '#16FFFFFF' : '#12FFFFFF',
    lensMaxOpacity: isDark ? 0.65 : 0.55,
    shadowColor: isDark ? '#52000000' : '#220E2038',
    inactiveInk: isDark ? '#8A94A6' : '#7A8493'
  };
}
