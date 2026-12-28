import AppKit
import SwiftUI

struct SettingsView: View {
  @ObservedObject var store: Store

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Divider()
      detailPane
    }
    .frame(minWidth: 680, minHeight: 480)
    .background(Color(nsColor: .windowBackgroundColor))
  }

  // MARK: - Sidebar

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable()
          .frame(width: 30, height: 30)
          .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
        VStack(alignment: .leading, spacing: 2) {
          Text("FlipBar")
            .font(.system(size: 14, weight: .semibold))
          HStack(spacing: 5) {
            Circle()
              .fill(statusColor)
              .frame(width: 6, height: 6)
            Text(statusText)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
      }
      .padding(.horizontal, 14)
      .padding(.top, 34)
      .padding(.bottom, 16)

      VStack(spacing: 3) {
        ForEach(SettingsSection.allCases) { section in
          sidebarItem(section)
        }
      }
      .padding(.horizontal, 10)

      Spacer()

      Divider().padding(.horizontal, 12)

      VStack(spacing: 8) {
        if store.trusted {
          if store.enabled {
            Button {
              store.setEnabled(false)
            } label: {
              Text("全部显示")
                .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
          } else {
            Button {
              store.setEnabled(true)
            } label: {
              Text("开启收纳")
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(!store.canEnable)
          }
        }
        Button("退出 FlipBar") {
          NSApp.terminate(nil)
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .padding(14)
    }
    .frame(width: 196)
    .background(.regularMaterial)
  }

  private func sidebarItem(_ section: SettingsSection) -> some View {
    let selected = store.settingsSection == section
    return Button {
      store.settingsSection = section
    } label: {
      HStack(spacing: 9) {
        Image(systemName: section.symbolName)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(selected ? Color.accentColor : Color.secondary)
          .frame(width: 18)
        Text(section.title)
          .font(.system(size: 13, weight: selected ? .semibold : .regular))
          .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.82))
        Spacer()
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(
        selected ? Color.accentColor.opacity(0.15) : Color.clear,
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
      .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  private var statusColor: Color {
    if !store.trusted { return .orange }
    if store.swapped { return .blue }
    if store.active { return .green }
    if store.enabled { return .orange }
    return .secondary.opacity(0.5)
  }

  private var statusText: String {
    if !store.trusted { return "需要辅助功能权限" }
    if store.swapped { return store.activePageName }
    if store.active { return "已收纳 · \(store.hiddenCount)" }
    if store.enabled { return "等待就绪" }
    return "已暂停"
  }

  // MARK: - Detail Pane

  private var detailPane: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        pageHeader
        if let message = store.message {
          HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
              .foregroundStyle(.orange)
            Text(message)
              .font(.callout)
              .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
              store.message = nil
            } label: {
              Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
          }
          .padding(12)
          .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        switch store.settingsSection {
        case .general:
          generalSection
        case .icons:
          MenuBarLayoutView(store: store)
        case .appearance:
          appearanceSection
        case .permissions:
          permissionsSection
        }
      }
      .padding(.horizontal, 24)
      .padding(.top, 28)
      .padding(.bottom, 24)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var pageHeader: some View {
    HStack(alignment: .center, spacing: 10) {
      Image(systemName: store.settingsSection.symbolName)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(Color.accentColor)
      Text(store.settingsSection.title)
        .font(.system(size: 20, weight: .semibold))
      if store.scanning {
        ProgressView().controlSize(.small)
      }
      Spacer()
      if store.trusted {
        Button {
          store.refresh()
        } label: {
          Label("重新扫描", systemImage: "arrow.clockwise")
        }
        .controlSize(.small)
      }
    }
  }

  // MARK: - General

  private var generalSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      settingsCard {
        HStack(spacing: 12) {
          Circle()
            .fill(statusColor)
            .frame(width: 10, height: 10)
          VStack(alignment: .leading, spacing: 3) {
            Text(statusSummaryTitle)
              .font(.system(size: 14, weight: .semibold))
            Text(store.caution ?? statusSummarySubtitle)
              .font(.callout)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
          Spacer()
          if !store.trusted {
            Button("授权辅助功能") {
              MenuAccess.request()
            }
            .buttonStyle(.borderedProminent)
          } else if store.enabled {
            Button("全部显示") {
              store.setEnabled(false)
            }
          } else {
            Button("开启收纳") {
              store.setEnabled(true)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!store.canEnable)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("交互与行为")
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            Toggle(
              "在菜单栏右侧滚动触发",
              isOn: Binding(get: { store.scroll }, set: store.setScroll)
            )
            Divider()
            HStack {
              Text("离开菜单栏后自动回到第 1 页")
              Spacer()
              Picker(
                "",
                selection: Binding(
                  get: { store.swapAutoReturnSeconds },
                  set: store.setSwapAutoReturnSeconds
                )
              ) {
                ForEach(AutoReturnDelay.allCases, id: \.rawValue) { delay in
                  Text(delay.title).tag(delay.rawValue)
                }
              }
              .pickerStyle(.segmented)
              .labelsHidden()
              .frame(width: 260)
            }
            Divider()
            Toggle(
              "平滑翻页提示与切换动画",
              isOn: Binding(
                get: { store.appearance.animateTransitions }, set: store.setAnimateTransitions)
            )
            if store.appearance.animateTransitions {
              HStack(spacing: 7) {
                Circle()
                  .fill(store.screenCaptureGranted ? Color.green : Color.orange)
                  .frame(width: 6, height: 6)
                Text(
                  store.screenCaptureGranted
                    ? "已授权屏幕录制：翻页时平滑淡化过渡并遮蔽图标重排"
                    : "开启屏幕录制权限后可启用顶部图标平滑淡化过渡"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                if !store.screenCaptureGranted {
                  Button("前往授权") {
                    MenuBarSlideTransition.requestScreenCaptureAccess()
                  }
                  .controlSize(.mini)
                }
              }
            }
          }
          .toggleStyle(.switch)
        }
      }
    }
  }

  private var statusSummaryTitle: String {
    if !store.trusted { return "尚未获得辅助功能权限" }
    if store.swapped { return "正在显示 \(store.activePageName)" }
    if store.active { return "收纳运行中（\(store.hiddenCount) 个图标）" }
    if store.enabled { return "等待收纳应用就绪" }
    return "已暂停收纳（全部显示中）"
  }

  private var statusSummarySubtitle: String {
    if !store.trusted { return "授权后即可扫描和收纳第三方菜单栏应用。" }
    if store.layout.order.isEmpty { return "前往「菜单栏布局」把不常用应用拖入第 2 页即可开始收纳。" }
    if store.active { return "在菜单栏右侧滚动或点击图标即可翻页切换，可随时点击「全部显示」恢复。" }
    return "已配置 \(store.layout.order.count) 个收纳应用，开启收纳后将在顶部菜单栏按页切换显示。"
  }

  // MARK: - Appearance

  private var appearanceSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("菜单栏图标")
        settingsCard {
          VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(
              columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
              spacing: 10
            ) {
              ForEach(MenuBarIcon.allCases, id: \.self) { icon in
                let isSelected = store.appearance.menuBarIcon == icon
                Button {
                  store.setMenuBarIcon(icon)
                } label: {
                  VStack(spacing: 6) {
                    HStack(spacing: 10) {
                      Image(systemName: icon.symbolName(isOpen: false, isActive: false))
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                      Image(systemName: "arrow.right")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary.opacity(0.5))
                      Image(systemName: icon.symbolName(isOpen: false, isActive: true))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                    }
                    Text(icon.title)
                      .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                  }
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 10)
                  .background(
                    isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                      .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.5 : 0.75
                      )
                  )
                }
                .buttonStyle(.plain)
              }
            }
            Divider()
            Toggle(
              "菜单栏显示收纳数量角标（翻页收纳页自动隐藏）",
              isOn: Binding(get: { store.appearance.showCountBadge }, set: store.setShowCountBadge)
            )
            .toggleStyle(.switch)
            Divider()
            ownIconSettings
          }
        }
      }
    }
  }

  private var ownIconSettings: some View {
    let pages = store.layout.pages
    let placement = Binding(
      get: { store.layout.ownIconPlacement }, set: store.setOwnIconPlacement)
    let pageMode: OwnIconPlacement = {
      if case .page = placement.wrappedValue { return placement.wrappedValue }
      return .page(pages[pages.count > 1 ? 1 : 0].id)
    }()
    return VStack(alignment: .leading, spacing: 8) {
      Picker("FlipBar 菜单栏图标", selection: placement) {
        Text("常驻所有页").tag(OwnIconPlacement.alwaysVisible)
        Text("仅在指定页显示").tag(pageMode)
        Text("始终隐藏").tag(OwnIconPlacement.alwaysHidden)
      }
      .pickerStyle(.segmented)
      if case .page = placement.wrappedValue {
        Picker("显示页面", selection: placement) {
          ForEach(pages) { page in
            Text(page.name).tag(OwnIconPlacement.page(page.id))
          }
        }
      }
      Text("隐藏图标时可在菜单栏右侧用滚轮翻页。随时可从聚焦搜索（Spotlight）或「应用程序」打开 FlipBar 进入设置。")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Permissions & Diagnostics

  private var permissionsSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("系统检查清单")
        settingsCard {
          VStack(spacing: 12) {
            diagnosticRow(
              title: "安装位置",
              ok: store.installed,
              status: store.installed ? "位于 /Applications" : "不在 /Applications（仅预览模式）",
              actionTitle: nil,
              action: nil
            )
            Divider()
            diagnosticRow(
              title: "辅助功能权限",
              ok: store.trusted,
              status: store.trusted ? "已授权" : "未授权",
              actionTitle: store.trusted ? "重新检查" : "打开设置",
              action: {
                if store.trusted {
                  store.refresh()
                } else {
                  MenuAccess.request()
                }
              }
            )
            Divider()
            diagnosticRow(
              title: "屏幕录制权限（可选）",
              ok: store.screenCaptureGranted,
              status: store.screenCaptureGranted ? "已授权（用于翻页平滑过渡）" : "未授权（仅影响翻页淡化动画）",
              actionTitle: store.screenCaptureGranted ? nil : "打开设置",
              action: store.screenCaptureGranted
                ? nil : { MenuBarSlideTransition.requestScreenCaptureAccess() }
            )
            Divider()
            diagnosticRow(
              title: "冲突工具检测",
              ok: store.conflict == nil,
              status: store.conflict.map { "检测到 \($0)，请先退出" } ?? "未发现冲突",
              actionTitle: nil,
              action: nil
            )
            Divider()
            diagnosticRow(
              title: "系统菜单栏接口",
              ok: store.supported,
              status: store.supported ? "macOS 27 MenuBarClientCore 可用" : "当前系统不支持收纳",
              actionTitle: nil,
              action: nil
            )
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("系统状态补偿")
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            Toggle(
              "收纳时在菜单栏代显勿扰/专注模式",
              isOn: Binding(get: { store.appearance.showFocusProxy }, set: store.setShowFocusProxy)
            )
            .toggleStyle(.switch)
            Divider()
            diagnosticRow(
              title: "完全磁盘访问（读取专注模式）",
              ok: store.fullDiskAccessGranted,
              status: store.fullDiskAccessGranted
                ? "已授权（精准还原勿扰/工作/睡眠/自定义图标）"
                : "未授权（收纳时需此权限读取系统专注状态与图标）",
              actionTitle: store.fullDiskAccessGranted ? nil : "打开设置",
              action: store.fullDiskAccessGranted
                ? nil : { store.openFullDiskAccessSettings() }
            )
            Divider()
            HStack(spacing: 8) {
              Text("当前专注模式检测")
                .font(.callout)
              Text("· \(store.focusDetectionTier)")
                .font(.caption)
                .foregroundStyle(.secondary)
              Spacer()
              if store.focusInfo.isActive {
                HStack(spacing: 5) {
                  Image(
                    nsImage: FocusSymbolRenderer.image(
                      for: store.focusInfo, pointSize: 13, weight: .medium)
                  )
                  .renderingMode(.template)
                  .foregroundStyle(Color.accentColor)
                  Text(store.focusInfo.displayLabel)
                    .font(.callout)
                    .foregroundStyle(Color.primary)
                }
              } else {
                Text("未开启")
                  .font(.callout)
                  .foregroundStyle(Color.secondary)
              }
              Button("立即检测") {
                store.refreshFocus()
              }
              .controlSize(.small)
            }
            Text("提示：代显图标出现后，可按住 ⌘ 拖动到控制中心或时钟旁，macOS 会记住该位置。")
              .font(.caption)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("安全与恢复")
        settingsCard {
          Text("FlipBar 仅持有临时的系统菜单栏显示限制，不修改任何系统偏好文件。若找不到菜单栏图标，只需在 Finder 中再次打开 FlipBar，应用会自动恢复全部显示并打开此设置窗口；退出 FlipBar 后系统也会立即解除限制。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private func diagnosticRow(
    title: String,
    ok: Bool,
    status: String,
    actionTitle: String?,
    action: (() -> Void)?
  ) -> some View {
    HStack(spacing: 10) {
      Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
        .foregroundStyle(ok ? Color.green : Color.orange)
      Text(title)
        .font(.callout.weight(.medium))
      Spacer()
      Text(status)
        .font(.callout)
        .foregroundStyle(.secondary)
      if let actionTitle, let action {
        Button(actionTitle, action: action)
          .controlSize(.small)
      }
    }
  }

  // MARK: - Helpers

  private func sectionTitle(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 12.5, weight: .semibold))
      .foregroundStyle(.secondary)
  }

  private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    content()
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.075), lineWidth: 0.75)
      )
  }
}
