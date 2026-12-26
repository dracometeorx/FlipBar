# FoldBar

macOS 27 · Apple Silicon · SwiftUI + AppKit · MIT

点击菜单栏图标，以网格或横向悬浮条（横条模式）访问选中的第三方菜单栏图标。应用图标来自本机，支持调整列数、图标大小、横条应用名称、菜单栏图标样式与收纳数量角标，并提供平滑展开与切换动画。拖动系统菜单栏或切换前台应用不会改变面板的排序。只管理启动中的第三方菜单栏应用，同一应用的多个图标一起收纳。

## 第一次使用

1. 退出 Drop Down、Icey 等同类工具。将 FoldBar.app 复制到系统的 /Applications 文件夹后打开。其他路径只提供面板预览，不会启用隐藏。
2. 点击顶部下箭头，打开「系统设置 → 隐私与安全性 → 辅助功能」，选择你信任的 FoldBar 副本并允许。首次授权后回到面板重新检查。如有必要，退出再打开。
3. 进入「管理」，点加号添加一个应用，点「完成」。此时仍显示原来的图标。先确认面板里点击图标能打开菜单，再开启收纳。
4. 点击「开启收纳」。使用上下箭头固定排列，用减号移出面板。可打开「在菜单栏右侧滚动展开」，在屏幕顶部右半边滚动触发。默认点击空白处或按 Esc 关闭。自动收起开启时，鼠标在面板外且闲置 15 秒后关闭，管理页不计时。
5. 右键点击下箭头可以管理、全部显示或退出。如果找不到下箭头，用 Finder 再次打开已运行的 FoldBar，应用会请求恢复显示并进入管理页。退出后系统解除本应用的显示限制。

## 自己编译

需要 macOS 27、Apple Silicon 及 Xcode 27 或其命令行工具。进入本目录运行以下命令。

    make check
    make install
    make run
    make clean
    open -R .build/FoldBar.app

第一条运行测试、编译并检查签名，`make install` 会安全替换 `/Applications/FoldBar.app` 并启动，`make run` 直接运行 `.build/FoldBar.app` 预览，`make clean` 清理构建产物，最后一条在 Finder 中定位应用。退出旧副本后把新应用放入 /Applications（或直接运行 `make install`）。make icon 可以从 Scripts/Icon.swift 再生成图标。若本机钥匙串中存在名为 `FoldBar Dev` 的代码签名证书，`compile.sh` 与 `make install` 会自动优先使用它（可通过 `SIGN_IDENTITY` 显式覆盖），否则回退到本地临时签名；无 Apple 公证。若收到下载来源警告，建议审核并在本机编译，无需关闭 Gatekeeper。首次从临时签名切换到固定证书时，可能需要在辅助功能中移除旧副本并重新勾选一次。

## 权限和数据

- 默认只请求辅助功能，用于枚举第三方应用的 `AXExtrasMenuBar`、读取菜单栏项目名称/位置，并在点击时调用 `AXPress`（必要时 `AXShowMenu`）。不会读取下拉菜单内容。见 [Access.swift](Sources/Access.swift)。
- 可选请求「屏幕录制」权限，用于通过 `ScreenCaptureKit` 在未隐藏期间捕获真实的菜单栏图标画面（在「外观 → 真实图标与系统状态」中可随时关闭或重新授权），未授权时自动回退为应用图标。见 [Capture.swift](Sources/Capture.swift)。
- 独立设置窗口支持「常驻（固定右侧）/ 可扩展多页（第 1、2、3… 页）/ 始终隐藏」四档分类；翻页模式下左键或滚轮循环翻页，右键菜单可直达任意页，点击「应用排序到菜单栏」可通过合成 `⌘ + 拖动` 将目标页按设定顺序排布并自动恢复鼠标位置。见 [Policy.swift](Sources/Policy.swift) 与 [Reorder.swift](Sources/Reorder.swift)。
- 切换白名单时采用「新断言激活后再释放旧断言」的重叠切换策略，并保留 `stickyAllowed` 以避免无关应用退出造成菜单栏图标闪烁。见 [Visibility.m](Sources/Visibility.m)。
- 开启「收纳时在菜单栏代显勿扰/专注模式」后，收纳期间会通过辅助功能识别控制中心的专注模式状态并在 FoldBar 旁补充图标提示，点击可打开专注模式设置或弹窗。
- 选择滚动展开后，使用 NSEvent 监听滚轮事件，根据鼠标位置和惯性判断是否展开。关闭该选项会移除监听。面板打开期间仅在本应用内部处理 Esc 和交互计时。
- 本地 UserDefaults 保存你选择的应用标识、顺序和开关。没有网络请求代码、账户、自动更新、遥测、屏幕捕获、定位服务、后台守护进程或第三方依赖。没有开启 App Sandbox。卸载时退出，移除 FoldBar.app 并在系统设置撤销权限。
- 这份源码没有导入任何个人偏好、应用列表、截图或凭据。

## 技术边界

公开的 NSStatusItem 控制自身图标。实际收纳使用本机 MenuBarClientCore 的非公开菜单栏可见性接口。适配代码只有 Sources/Visibility.m，运行时检查类和方法，持有临时显示限制，不写系统偏好文件。选中的应用按 bundle ID 处理。收纳开关默认关闭。未授权、在应用程序目录之外、识别到常见冲突工具或没有正在运行的已选项目时，不申请限制。拒绝、超时或点击明确失败时尝试解除限制。

macOS 更新可能使接口失效或改变行为。某些系统图标（例如专注模式）、时钟点击和部分安装在 /Applications 之外的应用也可能受影响。工作或会议期间若发现异常，请立即选择「全部显示」。没有访问系统输入法、控制中心或其他 Apple 图标的入口。不同应用对 AXPress 支持不同，有的会返回成功却不显示菜单，或将菜单定位在顶部原位置。这时点「全部显示」再直接使用原图标。未做强制鼠标移动或点击模拟。

## 验证范围

make test 在不隐藏真实图标的前提下验证分组、去重、顺序、允许列表、权限和冲突保护、滚动过滤及系统配置对象构建。它不会开启辅助功能，也不会更改正在运行的应用。

安装后建议用一个不重要的图标检查「面板点击 → 开启收纳 → 再次点击 → 全部显示 → 退出」。接着重启该应用检查排序，切换外接显示器测试弹窗。仅在真实机器授权后才能完成这些检查。

## 接口资料

- [Apple NSStatusItem](https://developer.apple.com/documentation/appkit/nsstatusitem)
- [Apple AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement)
- [Ellipsis 的 macOS 27 可见性实验记录](https://github.com/ronny/ellipsis/blob/main/docs/phase0.md)
- [SmartHiddenBar 对系统限制与菜单交互的说明](https://github.com/roypadina/SmartHiddenBar)

FoldBar 为独立实现。MIT 许可见 LICENSE，欢迎自行修改、重新命名和发布。
