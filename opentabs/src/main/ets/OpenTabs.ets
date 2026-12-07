import { curves, LengthMetrics } from '@kit.ArkUI';
import { PrismStrength, PrismSurface } from './PrismSurface';
import {
  DOCK_BAR_HEIGHT, DOCK_CAPSULE_INSET, DOCK_DRAG_THRESHOLD_VP,
  DOCK_PRESS_DAMPING, DOCK_PRESS_STIFFNESS, DOCK_RELEASE_DAMPING, DOCK_RELEASE_STIFFNESS,
  DOCK_SETTLE_DAMPING, DOCK_SETTLE_STIFFNESS,
  DockCapsulePalette, DockIndicatorTransform, computeDockTransform, dockIconScale, dockLabelScale,
  dockProximityWeight, dockReleaseSlot, dockSlotCenter, dockSlotIndexFromX, dockSlotWidth,
  dockSpringInitialVelocity, resolveDockCapsulePalette, shouldCancelDockVertical, shouldLockDockDrag
} from './DockMotion';
import { GLASS_THEME, createGlassModifier, immersiveMaterialUsable } from './GlassSurface';

export enum OpenTabsAction {
  Primary,
  Secondary
}

const LABEL: string = '###';
const CENTER_ACTION_SLOT: number = -1;
const FOUR_TABS: number[] = [0, 1, 2, 3];
const TABS_WITH_CENTER_ACTION: number[] = [0, 1, CENTER_ACTION_SLOT, 2, 3];
const BAR_RADIUS: number = DOCK_BAR_HEIGHT / 2;
const BAR_GAP: number = 12;
const BAR_SIDE_MARGIN: number = 16;
const LENS_OVERFLOW: number = 12;
const LIGHT_PALETTE: DockCapsulePalette = resolveDockCapsulePalette(false);
const DARK_PALETTE: DockCapsulePalette = resolveDockCapsulePalette(true);
const ACTIVE_COLOR: string = '#0A59F7';
const ACTION_BUTTON_TINT: string = '#BF0A59F7';

@Component
struct DockCapsule {
  @Prop @Watch('resetPrism') backgroundNode: string = '';
  @Prop @Watch('resetPrism') prismEnabled: boolean = true;
  @Prop @Watch('resetPrism') prismStrength: PrismStrength = PrismStrength.High;
  @State private prismVisible: boolean = false;
  private readonly railNode: string = 'OpenTabsRail-' + this.getUniqueId();
  private readonly symbolsNode: string = 'OpenTabsSymbols-' + this.getUniqueId();
  private readonly prismSurface: PrismSurface = new PrismSurface(
    (): DockIndicatorTransform => this.currentTransform(),
    (visible: boolean): void => { this.prismVisible = visible; });
  @Prop @Watch('onVisibleTabsChanged') visibleTabs: number[] = FOUR_TABS;
  @Prop @Watch('onActiveTabChanged') activeTab: number = 0;
  @Prop @Watch('onSideChanged') actionOnRight: boolean = true;
  @Prop darkMode: boolean = false;
  onTabChange: (index: number) => void = (_index: number): void => {};
  onCenterAction: () => void = (): void => {};

  @State private capsuleWidth: number = 0;
  @State private indicatorSlot: number = 0;
  @State private pressProgress: number = 0;
  @State private velocityX: number = 0;
  @State private dragDx: number = 0;

  private gestureActive: boolean = false;
  private pointerId: number = -1;
  private downTimeMs: number = 0;
  private downSlot: number = -1;
  private downX: number = 0;
  private downY: number = 0;
  private dragging: boolean = false;
  private cancelled: boolean = false;
  private lastVisibleTabsKey: string = '';
  private lastActionOnRight: boolean = true;
  private transformKey: string = '';
  private cachedTransform: DockIndicatorTransform = computeDockTransform(0, 0, 0, 0, 0, 0, true, false);
  private readonly capsuleModifier: AttributeModifier<ToggleAttribute> = createGlassModifier(true);
  private readonly lensModifier: AttributeModifier<ToggleAttribute> = createGlassModifier(false);

  private visibleTabsKey(): string {
    return this.visibleTabs.join(',');
  }

  aboutToAppear(): void {
    this.lastVisibleTabsKey = this.visibleTabsKey();
    this.lastActionOnRight = this.actionOnRight;
    this.indicatorSlot = this.activeSlot();
  }

  private resetPrism(): void {
    this.abortGesture(false);
  }

  aboutToDisappear(): void {
    this.prismSurface.disconnect();
    this.abortGesture(false);
  }

  private reducedMotion(): boolean {
    return !immersiveMaterialUsable();
  }

  private activeSlot(): number {
    return Math.max(0, this.visibleTabs.indexOf(this.activeTab));
  }

  private onActiveTabChanged(): void {
    if (this.gestureActive) {
      return;
    }
    const slot: number = this.activeSlot();
    if (this.indicatorSlot !== slot) {
      this.settle(slot, 0);
    }
  }

  private onVisibleTabsChanged(): void {
    const key: string = this.visibleTabsKey();
    if (key === this.lastVisibleTabsKey) {
      return;
    }
    this.lastVisibleTabsKey = key;
    this.abortGesture(true);
    this.indicatorSlot = this.activeSlot();
  }

  private onSideChanged(): void {
    if (this.actionOnRight === this.lastActionOnRight) {
      return;
    }
    this.lastActionOnRight = this.actionOnRight;
    this.abortGesture(true);
  }

  private spring(stiffness: number, damping: number, velocity: number, action: () => void): void {
    this.getUIContext().animateTo({ curve: curves.interpolatingSpring(velocity, 1, stiffness, damping) }, action);
  }

  private settle(slot: number, velocity: number): void {
    this.spring(DOCK_SETTLE_STIFFNESS, DOCK_SETTLE_DAMPING, velocity, (): void => {
      this.indicatorSlot = slot;
    });
  }

  private releasePress(slot: number, velocity: number): void {
    this.prismSurface.stop();
    this.spring(DOCK_RELEASE_STIFFNESS, DOCK_RELEASE_DAMPING, 0, (): void => {
      this.pressProgress = 0;
      this.velocityX = 0;
      this.dragDx = 0;
    });
    this.settle(slot, velocity);
  }

  private abortGesture(animated: boolean): void {
    const hadInteraction: boolean = this.gestureActive || this.pressProgress > 0 || this.dragDx !== 0;
    this.gestureActive = false;
    this.pointerId = -1;
    this.downSlot = -1;
    this.dragging = false;
    this.cancelled = false;
    if (!hadInteraction) {
      return;
    }
    const target: number = this.activeSlot();
    if (animated) {
      this.releasePress(target, 0);
    } else {
      this.prismSurface.stop();
      this.pressProgress = 0;
      this.velocityX = 0;
      this.dragDx = 0;
      this.indicatorSlot = target;
    }
  }

  private cancelTouch(): void {
    if (!this.cancelled) {
      this.cancelled = true;
      this.releasePress(this.activeSlot(), 0);
    }
  }

  private currentTransform(): DockIndicatorTransform {
    const count: number = this.visibleTabs.length;
    const reduced: boolean = this.reducedMotion();
    const key: string = `${this.capsuleWidth}|${count}|${this.indicatorSlot}|${this.pressProgress}|${this.velocityX}|${this.dragDx}|${this.actionOnRight ? 1 : 0}|${reduced ? 1 : 0}`;
    if (key !== this.transformKey) {
      this.cachedTransform = computeDockTransform(this.capsuleWidth, count, this.indicatorSlot, this.pressProgress,
        this.velocityX, this.dragDx, this.actionOnRight, reduced);
      this.transformKey = key;
    }
    return this.cachedTransform;
  }

  private palette(): DockCapsulePalette {
    return this.darkMode ? DARK_PALETTE : LIGHT_PALETTE;
  }

  private clampedPress(): number {
    return Math.min(1, Math.max(0, this.pressProgress));
  }

  private slotWeight(tabId: number): number {
    const idx: number = this.visibleTabs.indexOf(tabId);
    if (idx < 0) {
      return 0;
    }
    return dockProximityWeight(this.indicatorSlot, idx, this.pressProgress);
  }

  private highlighted(tabId: number): boolean {
    return this.activeTab === tabId || this.slotWeight(tabId) > 0.45;
  }

  private slotColor(tabId: number, icon: boolean): string {
    return this.highlighted(tabId) || (icon && tabId === CENTER_ACTION_SLOT)
      ? ACTIVE_COLOR : this.palette().inactiveInk;
  }

  private tabSymbol(tabId: number): Resource {
    const selected: boolean = this.activeTab === tabId;
    switch (tabId) {
      case 0: return selected ? $r('sys.symbol.house_fill') : $r('sys.symbol.house');
      case 1: return $r('sys.symbol.doc_text');
      case CENTER_ACTION_SLOT: return $r('sys.symbol.plus');
      case 2: return selected ? $r('sys.symbol.envelope_fill') : $r('sys.symbol.envelope');
      default: return selected ? $r('sys.symbol.person_fill') : $r('sys.symbol.person');
    }
  }

  private lensShadow(): ShadowOptions {
    const p: number = this.clampedPress();
    if (p <= 0.01) {
      return { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 };
    }
    return { radius: 16 * p, color: this.palette().shadowColor, offsetX: 0, offsetY: 4 * p };
  }

  private findTouch(touches: TouchObject[]): TouchObject | undefined {
    for (let i = 0; i < touches.length; i++) {
      if (touches[i].id === this.pointerId) {
        return touches[i];
      }
    }
    return undefined;
  }

  private startTouch(event: TouchEvent): void {
    if (this.capsuleWidth <= 0 || this.visibleTabs.length <= 0) {
      return;
    }
    if (this.gestureActive) {
      this.cancelTouch();
      return;
    }
    const primary: TouchObject | undefined = event.changedTouches.length > 0
      ? event.changedTouches[0]
      : (event.touches.length > 0 ? event.touches[0] : undefined);
    if (primary === undefined) {
      return;
    }
    this.gestureActive = true;
    this.pointerId = primary.id;
    this.downTimeMs = Date.now();
    this.downX = primary.x;
    this.downY = primary.y;
    this.downSlot = dockSlotIndexFromX(primary.x, this.capsuleWidth, this.visibleTabs.length);
    this.dragging = false;
    this.cancelled = event.touches.length > 1;
    if (!this.cancelled && this.downSlot >= 0) {
      const targetSlot: number = this.downSlot;
      if (this.prismEnabled && this.backgroundNode.length > 0) {
        this.prismSurface.expose(this.getUIContext(), this.backgroundNode, this.railNode, this.symbolsNode,
          this.prismStrength);
      }
      this.spring(DOCK_PRESS_STIFFNESS, DOCK_PRESS_DAMPING, 0, (): void => {
        this.pressProgress = 1;
        this.velocityX = 0;
        this.dragDx = 0;
        this.indicatorSlot = targetSlot;
      });
    }
  }

  private moveTouch(event: TouchEvent): void {
    if (!this.gestureActive) {
      return;
    }
    if (event.touches.length > 1) {
      this.cancelTouch();
      return;
    }
    if (this.cancelled) {
      return;
    }
    const tracked: TouchObject | undefined = this.findTouch(event.touches) ?? this.findTouch(event.changedTouches);
    if (tracked === undefined) {
      return;
    }
    const dx: number = tracked.x - this.downX;
    const dy: number = tracked.y - this.downY;
    const count: number = this.visibleTabs.length;
    if (!this.dragging) {
      if (shouldCancelDockVertical(dx, dy, false)) {
        this.cancelTouch();
        return;
      }
      if (shouldLockDockDrag(dx, dy, count)) {
        this.dragging = true;
      }
    }
    const slotWidth: number = dockSlotWidth(this.capsuleWidth, count);
    if (this.dragging && slotWidth > 0) {
      const rawSlot: number = (tracked.x - DOCK_CAPSULE_INSET) / slotWidth - 0.5;
      const clampedSlot: number = Math.max(-0.5, Math.min(count - 0.5, rawSlot));
      this.getUIContext().animateTo({ duration: 0 }, (): void => {
        this.indicatorSlot = clampedSlot;
        this.dragDx = dx;
      });
      this.prismSurface.invalidate();
    }
  }

  private activateTab(tabId: number, fromDrag: boolean): void {
    if (tabId === CENTER_ACTION_SLOT) {
      this.onCenterAction();
    } else if (!fromDrag || tabId !== this.activeTab) {
      this.onTabChange(tabId);
    }
  }

  private activateFromNonTouch(tabId: number): void {
    const slot: number = this.visibleTabs.indexOf(tabId);
    const target: number = slot >= 0 && tabId !== CENTER_ACTION_SLOT ? slot : this.activeSlot();
    this.settle(target, 0);
    this.activateTab(tabId, false);
  }

  private finishTouch(event: TouchEvent): void {
    if (!this.gestureActive) {
      return;
    }
    const lifted: TouchObject | undefined = this.findTouch(event.changedTouches);
    if (lifted === undefined) {
      return;
    }
    const count: number = this.visibleTabs.length;
    const fromDrag: boolean = this.dragging;
    const slot: number = dockReleaseSlot(lifted.x, lifted.y, this.capsuleWidth, count, this.downSlot,
      Date.now() - this.downTimeMs, lifted.x - this.downX, lifted.y - this.downY, fromDrag, this.cancelled);
    const target: number = slot >= 0 && this.visibleTabs[slot] !== CENTER_ACTION_SLOT ? slot : this.activeSlot();
    const velocity: number = fromDrag ? dockSpringInitialVelocity(this.velocityX,
      dockSlotCenter(this.indicatorSlot, this.capsuleWidth, count), dockSlotCenter(target, this.capsuleWidth, count)) : 0;

    this.gestureActive = false;
    this.pointerId = -1;
    this.downSlot = -1;
    this.dragging = false;
    this.cancelled = false;

    this.releasePress(target, velocity);
    if (slot >= 0) {
      this.activateTab(this.visibleTabs[slot], fromDrag);
    }
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.startTouch(event);
    } else if (event.type === TouchType.Move) {
      this.moveTouch(event);
    } else if (event.type === TouchType.Up) {
      this.finishTouch(event);
    } else if (event.type === TouchType.Cancel) {
      this.abortGesture(true);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (!immersiveMaterialUsable()) {
        Row()
          .width('100%')
          .height(DOCK_BAR_HEIGHT)
          .borderRadius(BAR_RADIUS)
          .backgroundColor(this.darkMode ? '#B326364F' : '#B3E8F0F8')
          .backgroundBlurStyle(BlurStyle.Thin)
          .shadow(ShadowStyle.OUTER_FLOATING_SM)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }

      WithTheme({ theme: GLASS_THEME, colorMode: this.darkMode ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
        Toggle({ type: ToggleType.Button, isOn: false })
          .width('100%')
          .height(DOCK_BAR_HEIGHT)
          .borderRadius(BAR_RADIUS)
          .clip(true)
          .backgroundColor(Color.Transparent)
          .selectedColor(Color.Transparent)
          .focusable(false)
          .accessibilityLevel('no')
          .hitTestBehavior(HitTestMode.None)
          .attributeModifier(this.capsuleModifier)
          .hoverEffect(HoverEffect.None)
      }

      if (this.currentTransform().renderWidth > 0 && this.visibleTabs.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width('100%')
            .height('100%')
            .borderRadius(this.currentTransform().borderRadius)
            .backgroundColor(this.palette().restFill)
            .border({ width: 0.6, color: this.palette().borderEnd })
            .opacity(1 - this.clampedPress())
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')

          if (this.prismEnabled && this.backgroundNode.length > 0) {
            Stack() {
              XComponent({ type: XComponentType.TEXTURE, controller: this.prismSurface })
                .width('100%')
                .height('100%')
                .backgroundColor(Color.Transparent)
                .hitTestBehavior(HitTestMode.None)
                .accessibilityLevel('no')
            }
            .width('100%')
            .height('100%')
            .borderRadius(this.currentTransform().borderRadius)
            .clip(true)
            .opacity(this.prismVisible ? this.clampedPress() : 0)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
          }
          if (immersiveMaterialUsable() && !this.prismVisible) {
            WithTheme({ theme: GLASS_THEME, colorMode: this.darkMode ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
              Toggle({ type: ToggleType.Button, isOn: false })
                .width('100%')
                .height('100%')
                .borderRadius(this.currentTransform().borderRadius)
                .clip(true)
                .backgroundColor(Color.Transparent)
                .selectedColor(Color.Transparent)
                .focusable(false)
                .accessibilityLevel('no')
                .hitTestBehavior(HitTestMode.None)
                .attributeModifier(this.lensModifier)
                .hoverEffect(HoverEffect.None)
                .opacity(this.clampedPress() * this.palette().lensMaxOpacity)
            }
          }

          Row()
            .width('100%')
            .height('100%')
            .borderRadius(this.currentTransform().borderRadius)
            .backgroundColor(this.palette().pressFill)
            .border({
              width: { top: 1.0, left: 0.9, right: 0.9, bottom: 0.8 },
              color: {
                top: this.palette().borderStart,
                left: this.palette().borderEnd,
                right: this.palette().borderEnd,
                bottom: this.palette().borderEnd
              }
            })
            .shadow(this.lensShadow())
            .opacity(this.clampedPress())
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')

          Stack({ alignContent: Alignment.TopStart }) {
            Row()
              .width('100%')
              .height(3)
              .radialGradient({
                center: [this.currentTransform().spotX, 0],
                radius: 10,
                colors: [[this.palette().spotCenter, 0], ['#00000000', 1]]
              })
              .hitTestBehavior(HitTestMode.None)
              .accessibilityLevel('no')
          }
          .width('100%')
          .height('100%')
          .borderRadius(this.currentTransform().borderRadius)
          .clip(true)
          .opacity(this.clampedPress())
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
        }
        .width(this.currentTransform().renderWidth)
        .height(this.currentTransform().renderHeight)
        .borderRadius(this.currentTransform().borderRadius)
        .clip(false)
        .translate({
          x: this.currentTransform().centerX - this.currentTransform().renderWidth / 2,
          y: this.currentTransform().liftY
        })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
      }

      Row() {
        ForEach(this.visibleTabs, (tabId: number) => {
          Column({ space: 2 }) {
            SymbolGlyph(this.tabSymbol(tabId))
              .fontSize(22)
              .fontColor([this.slotColor(tabId, true)])
              .scale({
                x: dockIconScale(this.slotWeight(tabId)),
                y: dockIconScale(this.slotWeight(tabId)),
                centerX: '50%',
                centerY: '50%'
              })

            Text(LABEL)
              .fontSize(10)
              .fontWeight(this.highlighted(tabId) ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.slotColor(tabId, false))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .scale({
                x: dockLabelScale(this.slotWeight(tabId)),
                y: dockLabelScale(this.slotWeight(tabId)),
                centerX: '50%',
                centerY: '50%'
              })
          }
          .layoutWeight(1)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .focusable(true)
          .accessibilityText(LABEL)
          .accessibilitySelected(this.activeTab === tabId)
          .hoverEffect(HoverEffect.None)
          .onClick((event: ClickEvent): void => {
            if (event.source === SourceType.KEY || event.source === SourceType.JOYSTICK) {
              this.activateFromNonTouch(tabId);
            }
          })
          .onAccessibilityActionIntercept((action: AccessibilityAction): AccessibilityActionInterceptResult => {
            if (action === AccessibilityAction.ACCESSIBILITY_CLICK) {
              this.activateFromNonTouch(tabId);
              return AccessibilityActionInterceptResult.ACTION_INTERCEPT;
            }
            return AccessibilityActionInterceptResult.ACTION_CONTINUE;
          })
        }, (tabId: number): string => String(tabId))
      }
      .width('100%')
      .height(DOCK_BAR_HEIGHT)
      .id(this.symbolsNode)
      .padding({ left: DOCK_CAPSULE_INSET, right: DOCK_CAPSULE_INSET })
      .translate({ x: this.currentTransform().panelOffsetX, y: 0 })
      .scale({
        x: this.currentTransform().panelScaleX,
        y: this.currentTransform().panelScaleY,
        centerX: '50%',
        centerY: '50%'
      })
      .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
      .onTouch((event: TouchEvent): void => this.handleTouch(event))
      .parallelGesture(
        PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: DOCK_DRAG_THRESHOLD_VP })
          .onActionUpdate((event: GestureEvent): void => {
            if (this.gestureActive && this.dragging && !this.cancelled && !this.reducedMotion()) {
              this.velocityX = event.velocityX;
              this.prismSurface.invalidate();
            }
          })
          .onActionEnd((): void => {
            if (!this.gestureActive) {
              this.velocityX = 0;
            }
          })
          .onActionCancel((): void => {
            this.velocityX = 0;
          }),
        GestureMask.Normal
      )
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        const width = newArea.width;
        if (typeof width === 'number' && width > 0 && Math.abs(width - this.capsuleWidth) > 0.5) {
          if (this.gestureActive) {
            this.abortGesture(false);
          }
          this.capsuleWidth = width;
        }
      })
    }
    .direction(Direction.Ltr)
    .width('100%')
    .height(DOCK_BAR_HEIGHT + 2 * LENS_OVERFLOW)
    .id(this.railNode)
    .clip(false)
    .hoverEffect(HoverEffect.None)
    .hitTestBehavior(HitTestMode.None)
  }
}

@Component
export struct OpenTabs {
  @Prop backgroundNode: string = '';
  @Prop prismEnabled: boolean = true;
  @Prop prismStrength: PrismStrength = PrismStrength.High;
  @Prop activeTab: number = 0;
  @Prop action: OpenTabsAction = OpenTabsAction.Primary;
  @Prop @Watch('onActionOnRightChanged') actionOnRight: boolean = true;
  @Prop darkMode: boolean = false;
  onTabChange: (index: number) => void = (_index: number): void => {};
  onPrimaryAction: () => void = (): void => {};
  onSecondaryAction: () => void = (): void => {};

  @State private renderedActionOnRight: boolean = true;

  private readonly actionButtonModifier: AttributeModifier<ToggleAttribute> =
    createGlassModifier(true, ACTION_BUTTON_TINT, ACTION_BUTTON_TINT);

  aboutToAppear(): void {
    this.renderedActionOnRight = this.actionOnRight;
  }

  private onActionOnRightChanged(): void {
    if (this.renderedActionOnRight !== this.actionOnRight) {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 170, 17) }, (): void => {
        this.renderedActionOnRight = this.actionOnRight;
      });
    }
  }

  build() {
    Flex({
      direction: this.renderedActionOnRight ? FlexDirection.Row : FlexDirection.RowReverse,
      alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(BAR_GAP) }
    }) {
      DockCapsule({
        backgroundNode: this.backgroundNode,
        prismEnabled: this.prismEnabled,
        prismStrength: this.prismStrength,
        visibleTabs: this.action === OpenTabsAction.Secondary ? TABS_WITH_CENTER_ACTION : FOUR_TABS,
        activeTab: FOUR_TABS.includes(this.activeTab) ? this.activeTab : 0,
        actionOnRight: this.renderedActionOnRight,
        darkMode: this.darkMode,
        onTabChange: (index: number): void => this.onTabChange(index),
        onCenterAction: (): void => this.onPrimaryAction()
      })
        .layoutWeight(1)

      Stack({ alignContent: Alignment.Center }) {
        WithTheme({ theme: GLASS_THEME, colorMode: this.darkMode ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
          Toggle({ type: ToggleType.Button, isOn: false })
            .width(DOCK_BAR_HEIGHT)
            .height(DOCK_BAR_HEIGHT)
            .borderRadius(BAR_RADIUS)
            .clip(true)
            .backgroundColor(Color.Transparent)
            .selectedColor(Color.Transparent)
            .focusable(false)
            .accessibilityLevel('no')
            .hitTestBehavior(HitTestMode.None)
            .attributeModifier(this.actionButtonModifier)
            .hoverEffect(HoverEffect.None)
        }

        SymbolGlyph(this.action === OpenTabsAction.Secondary
          ? $r('sys.symbol.magnifyingglass') : $r('sys.symbol.square_and_pencil'))
          .fontSize(24)
          .fontColor(['#FFFFFF'])
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
      .width(DOCK_BAR_HEIGHT)
      .height(DOCK_BAR_HEIGHT)
      .flexShrink(0)
      .borderRadius(BAR_RADIUS)
      .focusable(true)
      .accessibilityText(LABEL)
      .hoverEffect(HoverEffect.None)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick((): void => {
        if (this.action === OpenTabsAction.Secondary) {
          this.onSecondaryAction();
        } else {
          this.onPrimaryAction();
        }
      })
    }
    .direction(Direction.Ltr)
    .width('100%')
    .height(DOCK_BAR_HEIGHT + 2 * LENS_OVERFLOW)
    .padding({ left: BAR_SIDE_MARGIN, right: BAR_SIDE_MARGIN })
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
