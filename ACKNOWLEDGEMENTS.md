## 致谢（Acknowledgements）

本项目「全新悬浮底栏」的物理按压玻璃交互设计与弹簧动画曲线参数参考了以下开源项目（鸿蒙端代码均为基于 HarmonyOS ArkUI / `uiMaterial.ImmersiveMaterial` 的独立重写实现）：

- **[AndroidLiquidGlass (Backdrop)](https://github.com/Kyant0/AndroidLiquidGlass)** by [Kyant0](https://github.com/Kyant0)（Apache-2.0 License）  
  参考了 `LiquidBottomTabs` 与 `DampedDragAnimation` 的按压膨胀、水平跟手拖选、速度耦合挤捏（Squash & Stretch）、前景图标联动放大及按压/离手弹簧（`stiffness = 300`）交互思路。
- **[flutter_liquid_glasses](https://pub.dev/packages/flutter_liquid_glasses)**  
  参考了其整理的液态玻璃滑块弹簧刚度与阻尼参数（`k = 300, ζ ≈ 0.5` 与 `k = 250, ζ ≈ 0.6–0.7`），用于调校 ArkUI `interpolatingSpring` 的回弹与跨页归位手感。
