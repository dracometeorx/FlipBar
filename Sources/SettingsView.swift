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
          Text("FoldBar")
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
        Button("退出 FoldBar") {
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
    if store.swapped { return "收纳页" }
    if store.active { return "已收纳 · \(store.hiddenCount)" }
    if store.enabled { return "等待就绪" }
    return "仅面板"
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
          iconsSection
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
        sectionTitle("工作模式")
        HStack(alignment: .top, spacing: 12) {
          modeCard(
            style: .swap,
            title: "菜单栏翻页",
            badge: "推荐",
            symbol: "rectangle.on.rectangle",
            description: "点击或滚轮在「常驻页」与「收纳页」间原地切换，无需录屏，100% 实时原生图标。"
          )
          modeCard(
            style: .bar,
            title: "横向悬浮条",
            badge: nil,
            symbol: "rectangle.split.3x1",
            description: "点击在菜单栏下方展开紧凑横条（Ice Bar 风格），适合图标数量适中时快速访问。"
          )
          modeCard(
            style: .grid,
            title: "网格面板",
            badge: nil,
            symbol: "square.grid.2x2",
            description: "点击展开多列网格弹窗（Drop Down 风格），支持自定义列数与图标尺寸。"
          )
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
            Toggle(
              store.isSwapMode ? "闲置 10 秒后自动切回常驻页" : "闲置 15 秒后收起",
              isOn: Binding(get: { store.autoClose }, set: store.setClose)
            )
            Divider()
            Toggle(
              "平滑展开与切换动画",
              isOn: Binding(
                get: { store.appearance.animateTransitions }, set: store.setAnimateTransitions)
            )
          }
          .toggleStyle(.switch)
        }
      }
    }
  }

  private var statusSummaryTitle: String {
    if !store.trusted { return "尚未获得辅助功能权限" }
    if store.swapped { return "正在显示收纳页" }
    if store.active { return "收纳运行中（\(store.hiddenCount) 个图标）" }
    if store.enabled { return "等待收纳应用就绪" }
    return "仅面板模式（未隐藏系统图标）"
  }

  private var statusSummarySubtitle: String {
    if !store.trusted { return "授权后即可扫描和收纳第三方菜单栏应用。" }
    if store.layout.order.isEmpty { return "前往「图标管理」添加想要收纳的应用。" }
    if store.active { return "当前为「\(store.appearance.panelStyle.title)」模式，可随时点击「全部显示」恢复。" }
    return "已选择 \(store.layout.order.count) 个应用，开启收纳后将按当前模式隐藏它们。"
  }

  private func modeCard(
    style: PanelStyle,
    title: String,
    badge: String?,
    symbol: String,
    description: String
  ) -> some View {
    let selected = store.appearance.panelStyle == style
    return Button {
      store.setPanelStyle(style)
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
          Spacer()
          if let badge {
            Text(badge)
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(Color.accentColor)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.accentColor.opacity(0.14), in: Capsule())
          }
          Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.45))
        }
        Text(title)
          .font(.system(size: 13.5, weight: .semibold))
          .foregroundStyle(.primary)
        Text(description)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
      .padding(14)
      .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
      .background(
        selected ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.035),
        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(
            selected ? Color.accentColor : Color.primary.opacity(0.09),
            lineWidth: selected ? 1.5 : 0.75
          )
      )
    }
    .buttonStyle(.plain)
  }

  // MARK: - Icons

  private var iconsSection: some View {
    let query = store.settingsSearchText
    let pickedAll = store.layout.order
    let pickedFiltered = pickedAll.filter { id in
      let name = store.entries.first { $0.bundle == id }?.name ?? id
      return IconFilter.matches(name: name, bundle: id, query: query)
    }
    let availableAll = store.entries.reduce(into: [String]()) { ids, entry in
      if !ids.contains(entry.bundle) && !pickedAll.contains(entry.bundle) {
        ids.append(entry.bundle)
      }
    }
    let availableFiltered = availableAll.filter { id in
      let name = store.entries.first { $0.bundle == id }?.name ?? id
      return IconFilter.matches(name: name, bundle: id, query: query)
    }

    return VStack(alignment: .leading, spacing: 16) {
      if !store.trusted {
        settingsCard {
          HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
              .font(.system(size: 20))
              .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
              Text("需要辅助功能权限")
                .font(.headline)
              Text("授权后 FoldBar 才能扫描并管理第三方菜单栏应用图标。")
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("打开系统设置") {
              MenuAccess.request()
            }
            .buttonStyle(.borderedProminent)
          }
        }
      }

      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(.secondary)
        TextField("搜索应用名称或 Bundle ID…", text: $store.settingsSearchText)
          .textFieldStyle(.plain)
        if !query.isEmpty {
          Button {
            store.settingsSearchText = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
      )

      VStack(alignment: .leading, spacing: 8) {
        sectionTitle("已收纳应用（\(pickedAll.count)）")
        settingsCard {
          if pickedFiltered.isEmpty {
            Text(pickedAll.isEmpty ? "还没有添加收纳应用，从下方列表中点击「添加」即可。" : "没有匹配当前搜索的已收纳应用。")
              .font(.callout)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.vertical, 6)
          } else {
            VStack(spacing: 2) {
              ForEach(Array(pickedFiltered.enumerated()), id: \.element) { offset, id in
                let rank = (pickedAll.firstIndex(of: id) ?? offset) + 1
                iconManageRow(
                  id: id,
                  selected: true,
                  rank: rank,
                  canMoveUp: pickedAll.first != id,
                  canMoveDown: pickedAll.last != id
                )
                if offset < pickedFiltered.count - 1 {
                  Divider().padding(.leading, 40)
                }
              }
            }
          }
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        sectionTitle("未收纳的运行中菜单栏应用（\(availableAll.count)）")
        settingsCard {
          if availableFiltered.isEmpty {
            Text(
              store.scanning
                ? "正在扫描运行中的菜单栏应用…"
                : (availableAll.isEmpty ? "没有其他可添加的第三方菜单栏应用。" : "没有匹配当前搜索的应用。")
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
          } else {
            VStack(spacing: 2) {
              ForEach(Array(availableFiltered.enumerated()), id: \.element) { offset, id in
                iconManageRow(
                  id: id,
                  selected: false,
                  rank: nil,
                  canMoveUp: false,
                  canMoveDown: false
                )
                if offset < availableFiltered.count - 1 {
                  Divider().padding(.leading, 40)
                }
              }
            }
          }
        }
      }

      Text("提示：同一应用的多个菜单栏图标目前按应用分组收纳，下一步将支持每一页的独立排序与「常驻 / 收纳 / 始终隐藏」三档分类。")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func iconManageRow(
    id: String,
    selected: Bool,
    rank: Int?,
    canMoveUp: Bool,
    canMoveDown: Bool
  ) -> some View {
    let entry = store.entries.first { $0.bundle == id }
    let count = store.itemCount(for: id)
    let isHovered = store.hoveredRowID == id

    return HStack(spacing: 10) {
      if let rank {
        Text("#\(rank)")
          .font(.system(size: 11, weight: .medium, design: .monospaced))
          .foregroundStyle(.secondary)
          .frame(width: 24, alignment: .trailing)
      }
      AppImage(pid: entry?.pid ?? -1, size: 24)
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 6) {
          Text(entry?.name ?? id)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .truncationMode(.middle)
          if entry == nil {
            badgePill("离线", color: .secondary)
          } else if count > 1 {
            badgePill("\(count) 个图标", color: .blue)
          }
        }
        Text(id)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
      Spacer()
      if selected {
        Button {
          store.move(id, -1)
        } label: {
          Image(systemName: "chevron.up")
        }
        .buttonStyle(.borderless)
        .disabled(!canMoveUp)
        .help("上移")

        Button {
          store.move(id, 1)
        } label: {
          Image(systemName: "chevron.down")
        }
        .buttonStyle(.borderless)
        .disabled(!canMoveDown)
        .help("下移")

        Button {
          store.toggle(id)
        } label: {
          Image(systemName: "minus.circle")
            .font(.system(size: 15))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .help("移出收纳")
      } else {
        Button {
          store.toggle(id)
        } label: {
          Label("添加", systemImage: "plus.circle.fill")
            .font(.callout.weight(.medium))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Color.accentColor)
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(
      isHovered ? Color.primary.opacity(0.055) : Color.clear,
      in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
    .onHover { inside in
      if inside {
        store.hoveredRowID = id
      } else if store.hoveredRowID == id {
        store.hoveredRowID = nil
      }
    }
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
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("面板样式（网格 / 横条模式）")
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              Text("图标大小")
              Spacer()
              Picker(
                "",
                selection: Binding(get: { store.appearance.iconSize }, set: store.setIconSize)
              ) {
                ForEach(IconSize.allCases, id: \.self) { size in
                  Text(size.title).tag(size)
                }
              }
              .pickerStyle(.segmented)
              .labelsHidden()
              .frame(width: 180)
            }
            Divider()
            HStack {
              Text("网格列数")
              Spacer()
              Picker(
                "",
                selection: Binding(
                  get: { store.appearance.gridColumns }, set: store.setGridColumns)
              ) {
                Text("3 列").tag(3)
                Text("4 列").tag(4)
                Text("5 列").tag(5)
              }
              .pickerStyle(.segmented)
              .labelsHidden()
              .frame(width: 180)
            }
            Divider()
            Toggle(
              "横条模式显示应用名称",
              isOn: Binding(get: { store.appearance.barShowLabels }, set: store.setBarShowLabels)
            )
            .toggleStyle(.switch)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("真实菜单栏图标（屏幕录制）")
        settingsCard {
          VStack(alignment: .leading, spacing: 10) {
            Toggle(
              "显示真实菜单栏图标（仅网格/横条模式）",
              isOn: Binding(
                get: { store.appearance.captureLiveIcons }, set: store.setCaptureLiveIcons)
            )
            .toggleStyle(.switch)
            HStack(spacing: 8) {
              Circle()
                .fill(store.screenCaptureGranted ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
              Text(store.screenCaptureGranted ? "屏幕录制已授权" : "未授权屏幕录制（自动回退应用图标）")
                .font(.callout)
                .foregroundStyle(.secondary)
              Spacer()
              if store.screenCaptureGranted {
                Button(store.capturingIcons ? "捕获中…" : "立即捕获") {
                  store.recaptureLiveIcons()
                }
                .disabled(store.capturingIcons)
              } else {
                Button("前往授权") {
                  ScreenCaptureAccess.request()
                }
                .buttonStyle(.borderedProminent)
              }
            }
            Text("提示：「菜单栏翻页」模式直接在顶部渲染原生图标，无需屏幕录制权限。")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
      }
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
              status: store.screenCaptureGranted ? "已授权" : "未授权（不影响翻页模式）",
              actionTitle: store.screenCaptureGranted ? nil : "打开设置",
              action: store.screenCaptureGranted ? nil : { ScreenCaptureAccess.request() }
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
            HStack {
              Text("当前专注模式检测")
                .font(.callout)
              Spacer()
              Text(store.focusInfo.isActive ? store.focusInfo.displayLabel : "未开启")
                .font(.callout)
                .foregroundStyle(store.focusInfo.isActive ? Color.primary : Color.secondary)
              Button("立即检测") {
                store.refreshFocus()
              }
              .controlSize(.small)
            }
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle("安全与恢复")
        settingsCard {
          Text("FoldBar 仅持有临时的系统菜单栏显示限制，不修改任何系统偏好文件。若找不到菜单栏图标，只需在 Finder 中再次打开 FoldBar，应用会自动恢复全部显示并打开此设置窗口；退出 FoldBar 后系统也会立即解除限制。")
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

  private func badgePill(_ text: String, color: Color) -> some View {
    Text(text)
      .font(.system(size: 10, weight: .medium))
      .foregroundStyle(color)
      .padding(.horizontal, 6)
      .padding(.vertical, 1.5)
      .background(color.opacity(0.14), in: Capsule())
  }
}
