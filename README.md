# FlipBar

macOS 27 · Apple Silicon · SwiftUI + AppKit · 零第三方依赖 · MIT

轻量级 macOS 菜单栏分页管理工具：在菜单栏右侧上下滚动即可流畅翻页，配合窗口阴影保真过渡动画与可视化多页布局编辑器。

## 核心特性

- **滚轮双向循环翻页**：在屏幕顶部菜单栏右侧上/下滚动，可在多页之间按方向循环切换；点击菜单栏图标也可循环翻页，右键菜单可直达任意页面。支持离开菜单栏后自动回到第 1 页（3 / 5 / 10 / 15 秒或关闭）。
- **阴影保真平滑过渡**：授权屏幕录制后，基于 ScreenCaptureKit 透明抠图与实时帧缓冲阴影融合，在翻页淡出/淡入期间完整保留下方窗口投射到菜单栏底部的阴影，无接缝、无跳动、无残影；未授权时自动降级为直接切页。
- **可视化多页布局编辑器**：提供「常驻区 / 可扩展多页（第 1、2、3… 页）/ 始终隐藏区」拖拽排布与页内穿插排序；支持多图标应用（如 Stats）子项排序与按页通过 `⌘ + 拖动` 一键应用顺序。
- **灵活管理天气与自身图标**：
  - 将 macOS 独立天气菜单栏图标（`com.apple.weather.menu`）纳入布局，可自由分配到指定页、常驻或始终隐藏。
  - FlipBar 自身菜单栏图标支持三档显示策略：**常驻所有页** / **仅在指定页显示**（如第 2 页）/ **始终隐藏**。
- **专注模式代显**：收纳期间自动在菜单栏代显当前专注模式图标（工作、睡眠、减少干扰 `Apple Intelligence`、勿扰及自定义模式），点击直达原生专注模式切换面板。

## 编译与安装

需要 **macOS 27**、**Apple Silicon** 及 **Xcode 27** 或其 Command Line Tools：

```bash
make check      # 运行单元测试、编译并校验 Info.plist 与签名
make install    # 安装到 /Applications/FlipBar.app 并启动
make run        # 直接运行 .build/FlipBar.app 预览（仅预览，不启用收纳）
make icon       # 通过 Scripts/Icon.swift 重新生成 Resources/FlipBar.icns
make clean      # 清理构建产物
```

- **代码签名**：若本机钥匙串存在名为 `FlipBar Dev` 的代码签名证书，`Scripts/compile.sh` 与 `Scripts/install.sh` 会自动优先使用（也可通过 `SIGN_IDENTITY` 显式指定），否则回退到本地临时签名（`-`）。项目未做 Apple 公证；首次从临时签名切换为固定证书时，可能需要在系统设置中重新勾选辅助功能权限。
- **安装位置**：只有位于 `/Applications/FlipBar.app` 且未检测到常见冲突菜单栏工具（如 Ice、Thaw、Bartender、Hidden Bar、Drop Down 等）时，才会启用收纳。

## 权限、隐私与数据边界

| 权限 | 是否必需 | 用途 | 未授权降级 |
| --- | --- | --- | --- |
| **辅助功能** | 必需 | 枚举菜单栏图标与位置、监听滚轮翻页、点击专注代显打开系统专注面板、点击「应用排序」时模拟 `⌘ + 拖动` 调整顺序 | 仅打开设置窗口，不启用收纳 |
| **屏幕录制** | 可选 | 仅在翻页瞬间抓取顶部菜单栏窄条以生成透明淡化与阴影保真过渡动画 | 自动降级为无覆盖层直接切页 |
| **完全磁盘访问** | 可选 | 本地只读 `~/Library/DoNotDisturb/DB/` 以精准识别当前专注模式名称与专属图标 | 仅使用辅助功能回退检测 |

- **纯本地、零联网**：配置仅存储在本地 `UserDefaults` 中；没有网络请求、账户、遥测、自动更新或后台常驻守护进程，也不修改任何系统偏好文件。
- **自动排序提示**：点击「应用排序」时会使用 `CGEvent` 模拟 `⌘ + 拖动` 并自动恢复光标位置，执行前建议松开鼠标。

## 技术边界与安全恢复

- 菜单栏可见性控制使用 macOS 27 本机 `MenuBarClientCore` 私有框架，并严格隔离在 [Visibility.m](Sources/Visibility.m) 中（运行时动态加载并校验类与方法，不直接链接）。
- 专注模式私有 SF Symbol 图标回退加载隔离在 [FocusDetector.swift](Sources/FocusDetector.swift) 中。
- 切换白名单采用「新断言激活后再释放旧断言」的重叠策略，并在 `stickyAllowed` 下避免无关应用退出导致的闪烁。
- macOS 版本更新可能改变私有接口行为。若菜单栏显示异常或找不到 FlipBar 图标：
  - 点击「全部显示」或退出 FlipBar，系统会立即解除临时显示限制；
  - 若自身图标被隐藏，可通过聚焦搜索（Spotlight）或 Finder 再次打开 FlipBar 进入设置窗口。

## 验证范围

`make test` 在不修改真实菜单栏的前提下验证分组策略、多页导航、双向循环翻页、布局拖拽与穿插排序、天气可管理性、自身图标三档放置、专注模式数据库解析、透明抠图及窗口阴影融合算法（`433 checks passed`）。完整菜单栏隐藏效果、屏幕录制动画、专注面板跳转与多显示器边界需在 `/Applications/FlipBar.app` 实机授权后验证。

## 参考与许可

- [Apple NSStatusItem](https://developer.apple.com/documentation/appkit/nsstatusitem)
- [Apple AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement)
- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit)
- [Ellipsis 的 macOS 27 可见性实验记录](https://github.com/ronny/ellipsis/blob/main/docs/phase0.md)
- [SmartHiddenBar](https://github.com/roypadina/SmartHiddenBar)

MIT License，详见 [LICENSE](LICENSE)。
