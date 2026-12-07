import { OpenTabs, OpenTabsAction, PrismStrength, SmartGripController } from 'opentabs';

const LABEL: string = '###';
PersistentStorage.persistProp('OpenTabsDemoPrism', true);
PersistentStorage.persistProp('OpenTabsDemoStrength', PrismStrength.High);

@Entry({ useSharedStorage: true })
@Component
struct MainPage {
  @StorageLink('OpenTabsDemoPrism') private usePrism: boolean = true;
  @StorageLink('OpenTabsDemoStrength') private intensity: PrismStrength = PrismStrength.High;
  private readonly canvasKey: string = 'OpenTabsSample-' + this.getUniqueId();
  @LocalStorageProp('darkMode') darkMode: boolean = false;
  @LocalStorageProp('appForeground') @Watch('syncSmartGrip') appForeground: boolean = true;
  @State private activeTab: number = 0;
  @State private action: OpenTabsAction = OpenTabsAction.Primary;
  @State private smartGripEnabled: boolean = true;
  @State private actionOnRight: boolean = true;

  private readonly smartGrip: SmartGripController = new SmartGripController();
  private pageVisible: boolean = false;

  onPageShow(): void {
    this.pageVisible = true;
    this.syncSmartGrip();
  }

  onPageHide(): void {
    this.pageVisible = false;
    this.syncSmartGrip();
  }

  aboutToDisappear(): void {
    this.pageVisible = false;
    this.smartGrip.stop();
  }

  private syncSmartGrip(): void {
    if (!this.smartGripEnabled) {
      this.smartGrip.stop();
      this.actionOnRight = true;
      return;
    }
    if (!this.appForeground || !this.pageVisible) {
      this.smartGrip.stop();
      return;
    }
    this.smartGrip.start((targetRight: boolean): void => {
      this.actionOnRight = targetRight;
    });
  }

  @Builder
  private actionOption(action: OpenTabsAction, icon: Resource) {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 6 }) {
        SymbolGlyph(icon)
          .fontSize(18)
          .fontColor([this.action === action ? '#FFFFFF' : this.darkMode ? '#B8CCFF' : '#163D91'])
          .accessibilityLevel('no')
        Text(LABEL)
          .fontSize(14)
          .fontColor(this.action === action ? '#FFFFFF' : this.darkMode ? '#B8CCFF' : '#163D91')
      }
      .padding({ left: 14, right: 14 })
    }
    .height(40)
    .backgroundColor(this.action === action ? '#0A59F7' : this.darkMode ? '#303C57' : '#DDE8FC')
    .accessibilityText(LABEL)
    .accessibilitySelected(this.action === action)
    .onClick((): void => {
      this.action = action;
    })
  }

  private acknowledgeAction(): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: LABEL });
    } catch (error) {
      console.error(String(error));
    }
  }

  @Builder
  private strengthOption(value: PrismStrength) {
    Button(LABEL, { type: ButtonType.Capsule })
      .fontSize(14)
      .fontColor(this.intensity === value ? '#FFFFFF' : this.darkMode ? '#B8CCFF' : '#163D91')
      .backgroundColor(this.intensity === value ? '#0A59F7' : this.darkMode ? '#303C57' : '#DDE8FC')
      .height(36)
      .layoutWeight(1)
      .accessibilitySelected(this.intensity === value)
      .onClick((): void => { this.intensity = value; })
  }

  @Builder
  private controls() {
    Column() {
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Text(LABEL)
            .fontSize(14)
            .fontColor(this.darkMode ? '#B8CCFF' : '#163D91')
          Toggle({ type: ToggleType.Switch, isOn: this.smartGripEnabled })
            .selectedColor('#0A59F7')
            .accessibilityText(LABEL)
            .onChange((isOn: boolean): void => {
              this.smartGripEnabled = isOn;
              this.syncSmartGrip();
            })
        }
        .height(40)
        .padding({ left: 14, right: 10 })
        .borderRadius(20)
        .backgroundColor(this.darkMode ? '#303C57' : '#DDE8FC')

        Blank()

        this.actionOption(OpenTabsAction.Primary, $r('sys.symbol.square_and_pencil'))
        this.actionOption(OpenTabsAction.Secondary, $r('sys.symbol.magnifyingglass'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 16 })

      Row({ space: 8 }) {
        Text(LABEL)
          .fontSize(14)
          .fontColor(this.darkMode ? '#B8CCFF' : '#163D91')
        Toggle({ type: ToggleType.Switch, isOn: this.usePrism })
          .selectedColor('#0A59F7')
          .accessibilityText(LABEL)
          .onChange((enabled: boolean): void => { this.usePrism = enabled; })
        if (this.usePrism) {
          this.strengthOption(PrismStrength.Medium)
          this.strengthOption(PrismStrength.High)
          this.strengthOption(PrismStrength.Ultra)
        }
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 10 })
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.controls()
        Blank()
      }
      .id(this.canvasKey)
      .width('100%')
      .height('100%')
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: this.darkMode
          ? [['#171E32', 0], ['#345278', 0.64], ['#35365A', 1]]
          : [['#F0F5FF', 0], ['#BCD5F8', 0.64], ['#C8C7ED', 1]]
      })

      OpenTabs({
        backgroundNode: this.canvasKey,
        prismEnabled: this.usePrism && this.appForeground,
        prismStrength: this.intensity,
        activeTab: this.activeTab,
        action: this.action,
        actionOnRight: this.actionOnRight,
        darkMode: this.darkMode,
        onTabChange: (index: number): void => { this.activeTab = index; },
        onPrimaryAction: (): void => this.acknowledgeAction(),
        onSecondaryAction: (): void => this.acknowledgeAction()
      })
        .margin({ bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .clip(false)
  }
}
