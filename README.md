# OpenTabs

OpenTabs 是一个基于 HarmonyOS ArkUI 构建的物理按压液态玻璃悬浮底栏组件，结合 `uiMaterial.ImmersiveMaterial`（`ULTRA_THIN`）沉浸光感材质、EGL / OpenGL ES 3.0 边缘折射色散着色器、弹簧动力学交互与智感握姿左右手自适应能力实现。

## 特性

- **边缘折射与色散（Prism）**：基于原生 C++ NAPI + EGL / OpenGL ES 3.0 渲染，按压瞬间一次性采样局部背景与页签行轮廓，拖动过程复用纹理以保证流畅度；仅在透镜边缘绘制折射与三通道色散彩边，中心保持通透并沿用原生材质，前景图标与文字保持清晰实色。提供 `Medium` / `High` / `Ultra` 三档光学强度，采样不可用或关闭时自动回退至原生系统材质。
- **沉浸光感材质底座**：基于 `uiMaterial.ImmersiveMaterial` 实现透明玻璃底座与按压透镜，在 API < 26 或不支持该材质的环境下自动回退至 `BlurStyle.Thin` 模糊效果。
- **物理按压与水平跟手拖选**：按下时玻璃透镜弹性膨胀并浮现高光边缘，支持横向滑动实时跟手切换页签，纵向滑动超出阈值自动取消以防误触。
- **速度耦合形变与弹簧归位**：结合横向滑动速度动态调整透镜挤捏比例（Squash & Stretch）、底座微位移以及前景图标/文字邻近放大，离手后使用 ArkUI `curves.interpolatingSpring` 依据当前速度自然回弹归位。
- **智感握姿左右手自适应**：内置 `SmartGripController`（基于 `@kit.MultimodalAwarenessKit` `holdingHandChanged` 监听与 260ms 防抖），识别单手握持切换时以弹簧动画整体镜像交换胶囊与侧边圆钮位置，并同步调整透镜防碰撞边缘余量。
- **双模式布局与深浅色适配**：支持标准 4 页签模式及带居中动作槽位的 5 槽位模式，自动适配系统深色/浅色模式，并支持键盘、鼠标及无障碍点击交互。

## 项目结构

```text
OpenTabs/
├── opentabs/                               # 可复用的 ArkUI HAR 组件模块
│   ├── Index.ets                           # 模块导出入口
│   ├── build-profile.json5                 # 原生 CMake 与 ABI（arm64-v8a / x86_64）配置
│   └── src/main/
│       ├── cpp/                            # NAPI + EGL / GLES 3.0 边缘光学渲染模块
│       │   ├── CMakeLists.txt
│       │   ├── PrismProgram.h              # 边缘折射色散 GLSL 着色器
│       │   ├── PrismSurface.cpp            # NativeWindow / EGL 上下文与异步渲染桥接
│       │   └── types/libopentabs_prism/    # ArkTS 类型声明
│       ├── ets/
│       │   ├── OpenTabs.ets                # 悬浮底栏主组件（OpenTabs / DockCapsule）
│       │   ├── PrismSurface.ets            # 按压采样、纹理生命周期与三档强度控制
│       │   ├── DockMotion.ets              # 弹簧参数、形变计算与手势判定逻辑
│       │   ├── GlassSurface.ets            # ImmersiveMaterial 材质缓存与主题封装
│       │   └── SmartGripController.ets     # 智感握姿监听与防抖控制器
│       └── resources/rawfile/opentabs/     # 随 HAR 分发的第三方 LICENSE 与 NOTICE
├── entry/                                  # 示例演示应用（HAP）
│   └── src/main/
│       ├── module.json5                    # 材质元数据与手势权限声明
│       ├── resources/base/element/string.json
│       └── ets/
│           ├── entryability/EntryAbility.ets
│           └── pages/mainPage.ets
├── ACKNOWLEDGEMENTS.md                     # 致谢文档
└── LICENSE                                 # Apache-2.0 许可证
```

## 运行示例

1. 使用 DevEco Studio 打开项目根目录并同步依赖（含 HAR 内置的 C++ 原生构建）。
2. 确保已配置 HarmonyOS SDK 26 环境，构建并运行 `entry` 模块（入口页面为 [mainPage.ets](entry/src/main/ets/pages/mainPage.ets)）。
3. 示例界面中的所有展示文案与提示统一占位为 `###`。页面顶部控制栏包含：
   - **第一行左侧开关**：开启/关闭智感握姿监听（需支持智感握姿的 HarmonyOS 真机；关闭后圆钮自动弹簧归位至右侧）。
   - **第一行右侧模式切换**：
     - **主模式（`OpenTabsAction.Primary`）**：胶囊包含 4 个页签，侧边圆钮触发 `onPrimaryAction`。
     - **扩展模式（`OpenTabsAction.Secondary`）**：胶囊包含 4 个页签与居中 `+` 槽位（触发 `onPrimaryAction` 后自动回弹至当前页签），侧边圆钮触发 `onSecondaryAction`。
   - **第二行边缘色散控制**：左侧开关控制是否启用边缘折射色散，开启后右侧三个按钮从左至右依次切换 `PrismStrength.Medium`、`PrismStrength.High`、`PrismStrength.Ultra`（默认开启并选中 `High`，示例页会通过 `PersistentStorage` 持久化选择）。

## 接入指南

### 1. 添加本地 HAR 依赖

在应用模块的 `oh-package.json5` 中引入 `opentabs`（模块内置原生动态库 `libopentabs_prism.so`，支持 `arm64-v8a` 与 `x86_64`）：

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

如需启用边缘折射色散，请将背景内容与 `OpenTabs` 放在同一个 `Stack` 的同级节点中：背景节点需覆盖底栏所在区域，并为其设置当前页面内唯一的 `.id(...)` 后通过 `backgroundNode` 传入。若省略 `backgroundNode`、关闭 `prismEnabled` 或运行时采样失败，组件将自动无缝回退至原有原生沉浸材质。

```ets
import { OpenTabs, OpenTabsAction, PrismStrength, SmartGripController } from 'opentabs';

@Component
struct DemoPage {
  @State activeTab: number = 0;
  @State action: OpenTabsAction = OpenTabsAction.Primary;
  @State actionOnRight: boolean = true;
  @State darkMode: boolean = false;

  private readonly canvasKey: string = 'Example-' + this.getUniqueId();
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
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Text('###')
      }
      .id(this.canvasKey)
      .width('100%')
      .height('100%')
      .backgroundColor(this.darkMode ? '#171E32' : '#F0F5FF')

      OpenTabs({
        backgroundNode: this.canvasKey,
        prismEnabled: true,
        prismStrength: PrismStrength.High,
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
}
```

### 组件参数

| 参数 / 回调 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `backgroundNode` | `string` | `''` | 覆盖底栏区域的同级背景节点 ID（仅包含背景内容）；留空时跳过边缘色散采样并回退原生材质。 |
| `prismEnabled` | `boolean` | `true` | 是否启用按压时的边缘折射与色散渲染。 |
| `prismStrength` | `PrismStrength` | `PrismStrength.High` | 边缘光学强度：`Medium`、`High`、`Ultra` 三档。 |
| `activeTab` | `number` | `0` | 当前选中的页签索引（`0`–`3`）。 |
| `action` | `OpenTabsAction` | `OpenTabsAction.Primary` | 底栏动作模式：`Primary`（4 页签）或 `Secondary`（带居中动作槽位）。 |
| `actionOnRight` | `boolean` | `true` | 侧边圆钮位于右侧（`true`）或左侧（`false`），变化时以弹簧动画镜像交换布局。 |
| `darkMode` | `boolean` | `false` | 是否启用深色外观配色。 |
| `onTabChange` | `(index: number) => void` | `() => {}` | 页签切换回调，返回新选中的索引（`0`–`3`）。 |
| `onPrimaryAction` | `() => void` | `() => {}` | 主动作回调（`Primary` 模式下为侧边圆钮，`Secondary` 模式下为胶囊居中槽位）。 |
| `onSecondaryAction` | `() => void` | `() => {}` | 扩展动作回调（`Secondary` 模式下为侧边圆钮）。 |

## 致谢（Acknowledgements）

详见 [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md) 以及随 HAR 分发的 [NOTICE](opentabs/src/main/resources/rawfile/opentabs/NOTICE)。

OpenTabs 的按压交互、弹簧参数与边缘光学算法参考了以下项目：

- **[HarmonyOSLiquidGlass](https://github.com/Liu-gt/HarmonyOSLiquidGlass)** by Liugt（Apache-2.0）  
  边缘着色器参考其七点采样和色散参数，采用独立页签轮廓纹理、局部背景采样与透明中心。
- **[AndroidLiquidGlass (Backdrop)](https://github.com/Kyant0/AndroidLiquidGlass)** by [Kyant0](https://github.com/Kyant0)（Apache-2.0 License）  
  参考了 `LiquidBottomTabs` 与 `DampedDragAnimation` 的按压膨胀、水平跟手拖选、速度耦合挤捏（Squash & Stretch）、前景图标联动放大及按压/离手弹簧（`stiffness = 300`）交互思路。
- **[flutter_liquid_glasses](https://pub.dev/packages/flutter_liquid_glasses)**  
  参考了其整理的液态玻璃滑块弹簧刚度与阻尼参数（`k = 300, ζ ≈ 0.5` 与 `k = 250, ζ ≈ 0.6–0.7`），用于调校 ArkUI `interpolatingSpring` 的回弹与跨页归位手感。

## 许可证

本项目基于 [Apache License 2.0](LICENSE) 开源；边缘着色器涉及的上游版权与修改说明保留于 [opentabs/src/main/resources/rawfile/opentabs/NOTICE](opentabs/src/main/resources/rawfile/opentabs/NOTICE) 与 [LICENSE](opentabs/src/main/resources/rawfile/opentabs/LICENSE)。
