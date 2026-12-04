# OpenTabs

OpenTabs 是一个基于 HarmonyOS ArkUI 构建的物理按压液态玻璃悬浮底栏组件，采用 `uiMaterial.ImmersiveMaterial`（`ULTRA_THIN`）沉浸光感材质、弹簧动力学交互与智感握姿左右手自适应能力实现。

## 特性

- **沉浸光感材质底座**：基于 `uiMaterial.ImmersiveMaterial` 实现透明玻璃底座与按压透镜，在 API < 26 或不支持该材质的环境下自动回退至 `BlurStyle.Thin` 模糊效果。
- **物理按压与水平跟手拖选**：按下时玻璃透镜弹性膨胀并浮现高光边缘，支持横向滑动实时跟手切换页签，纵向滑动超出阈值自动取消以防误触。
- **速度耦合形变与弹簧归位**：结合横向滑动速度动态调整透镜挤捏比例（Squash & Stretch）、底座微位移以及前景图标/文字邻近放大，离手后使用 ArkUI `curves.interpolatingSpring` 依据当前速度自然回弹归位。
- **智感握姿左右手自适应**：内置 `SmartGripController`（基于 `@kit.MultimodalAwarenessKit` `holdingHandChanged` 监听与 260ms 防抖），识别单手握持切换时以弹簧动画整体镜像交换胶囊与侧边圆钮位置，并同步调整透镜防碰撞边缘余量。
- **双模式布局与深浅色适配**：支持标准 4 页签模式及带居中动作槽位的 5 槽位模式，自动适配系统深色/浅色模式，并支持键盘、鼠标及无障碍点击交互。

## 项目结构

```text
OpenTabs/
├── opentabs/                      # 可复用的 ArkUI HAR 组件模块
│   ├── Index.ets                  # 模块导出入口
│   └── src/main/ets/
│       ├── OpenTabs.ets           # 悬浮底栏主组件（OpenTabs / DockCapsule）
│       ├── DockMotion.ets         # 弹簧参数、形变计算与手势判定逻辑
│       ├── GlassSurface.ets       # ImmersiveMaterial 材质缓存与主题封装
│       └── SmartGripController.ets # 智感握姿监听与防抖控制器
├── entry/                         # 示例演示应用（HAP）
│   └── src/main/
│       ├── module.json5           # 材质元数据与手势权限声明
│       ├── resources/base/element/string.json
│       └── ets/
│           ├── entryability/EntryAbility.ets
│           └── pages/mainPage.ets
├── ACKNOWLEDGEMENTS.md            # 致谢文档
└── LICENSE                        # Apache-2.0 许可证
```

## 运行示例

1. 使用 DevEco Studio 打开项目根目录并同步依赖。
2. 确保已配置 HarmonyOS SDK 26 环境，构建并运行 `entry` 模块（入口页面为 [mainPage.ets](entry/src/main/ets/pages/mainPage.ets)）。
3. 示例界面中的所有展示文案与提示统一占位为 `###`。页面顶部控制栏包含：
   - **左上角开关**：开启/关闭智感握姿监听（需支持智感握姿的 HarmonyOS 真机；关闭后圆钮自动弹簧归位至右侧）。
   - **右上角模式切换**：
     - **主模式（`OpenTabsAction.Primary`）**：胶囊包含 4 个页签，侧边圆钮触发 `onPrimaryAction`。
     - **扩展模式（`OpenTabsAction.Secondary`）**：胶囊包含 4 个页签与居中 `+` 槽位（触发 `onPrimaryAction` 后自动回弹至当前页签），侧边圆钮触发 `onSecondaryAction`。

## 接入指南

### 1. 添加本地 HAR 依赖

在应用模块的 `oh-package.json5` 中引入 `opentabs`：

```json5
{
  "dependencies": {
    "opentabs": "file:../opentabs"
  }
}
```

### 2. 配置材质元数据与智感握姿权限

在入口模块的 `module.json5` 中开启沉浸材质，并按需声明 `ohos.permission.DETECT_GESTURE` 权限以使用 `SmartGripController`：

```json5
"requestPermissions": [
  {
    "name": "ohos.permission.DETECT_GESTURE",
    "reason": "$string:smart_grip_reason",
    "usedScene": {
      "abilities": ["EntryAbility"],
      "when": "inuse"
    }
  }
],
"metadata": [
  { "name": "ohos.arkui.UIMaterial.state", "value": "enable" }
]
```

### 3. 在页面中使用

```ets
import { OpenTabs, OpenTabsAction, SmartGripController } from 'opentabs';

@Component
struct DemoPage {
  @State activeTab: number = 0;
  @State action: OpenTabsAction = OpenTabsAction.Primary;
  @State actionOnRight: boolean = true;
  @State darkMode: boolean = false;

  private readonly smartGrip: SmartGripController = new SmartGripController();

  onPageShow(): void {
    this.smartGrip.start((targetRight: boolean): void => {
      this.actionOnRight = targetRight;
    });
  }

  onPageHide(): void {
    this.smartGrip.stop();
  }

  aboutToDisappear(): void {
    this.smartGrip.stop();
  }

  build() {
    OpenTabs({
      activeTab: this.activeTab,
      action: this.action,
      actionOnRight: this.actionOnRight,
      darkMode: this.darkMode,
      onTabChange: (index: number): void => {
        this.activeTab = index;
      },
      onPrimaryAction: (): void => {},
      onSecondaryAction: (): void => {}
    })
  }
}
```

### 组件参数

| 参数 / 回调 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `activeTab` | `number` | `0` | 当前选中的页签索引（`0`–`3`）。 |
| `action` | `OpenTabsAction` | `OpenTabsAction.Primary` | 底栏动作模式：`Primary`（4 页签）或 `Secondary`（带居中动作槽位）。 |
| `actionOnRight` | `boolean` | `true` | 侧边圆钮位于右侧（`true`）或左侧（`false`），变化时以弹簧动画镜像交换布局。 |
| `darkMode` | `boolean` | `false` | 是否启用深色外观配色。 |
| `onTabChange` | `(index: number) => void` | `() => {}` | 页签切换回调，返回新选中的索引（`0`–`3`）。 |
| `onPrimaryAction` | `() => void` | `() => {}` | 主动作回调（`Primary` 模式下为侧边圆钮，`Secondary` 模式下为胶囊居中槽位）。 |
| `onSecondaryAction` | `() => void` | `() => {}` | 扩展动作回调（`Secondary` 模式下为侧边圆钮）。 |

## 致谢（Acknowledgements）

详见 [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md)。

本项目「全新悬浮底栏」的物理按压玻璃交互设计与弹簧动画曲线参数参考了以下开源项目（鸿蒙端代码均为基于 HarmonyOS ArkUI / `uiMaterial.ImmersiveMaterial` 的独立重写实现）：

- **[AndroidLiquidGlass (Backdrop)](https://github.com/Kyant0/AndroidLiquidGlass)** by [Kyant0](https://github.com/Kyant0)（Apache-2.0 License）  
  参考了 `LiquidBottomTabs` 与 `DampedDragAnimation` 的按压膨胀、水平跟手拖选、速度耦合挤捏（Squash & Stretch）、前景图标联动放大及按压/离手弹簧（`stiffness = 300`）交互思路。
- **[flutter_liquid_glasses](https://pub.dev/packages/flutter_liquid_glasses)**  
  参考了其整理的液态玻璃滑块弹簧刚度与阻尼参数（`k = 300, ζ ≈ 0.5` 与 `k = 250, ζ ≈ 0.6–0.7`），用于调校 ArkUI `interpolatingSpring` 的回弹与跨页归位手感。

## 许可证

本项目基于 [Apache License 2.0](LICENSE) 开源。
