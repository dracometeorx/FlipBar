import AppKit
import SwiftUI

private struct TilePressStyle: ButtonStyle {
  let animate: Bool
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
      .animation(animate ? .snappy(duration: 0.14) : nil, value: configuration.isPressed)
  }
}

private struct Tile: View {
  let item: Extra
  let label: String
  let iconSize: IconSize
  let liveIcon: NSImage?
  let animate: Bool
  let hovered: Bool
  let onHoverChanged: (Bool) -> Void
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 5) {
        if let liveIcon {
          Image(nsImage: liveIcon)
            .interpolation(.high)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: iconSize.gridTileWidth - 14, maxHeight: iconSize.gridIconDimension)
            .frame(height: iconSize.gridIconDimension)
            .shadow(color: .black.opacity(0.1), radius: 1, y: 0.5)
        } else {
          AppImage(pid: item.pid, size: iconSize.gridIconDimension)
            .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
        }
        Text(label)
          .font(.system(size: iconSize == .compact ? 10 : 10.5, weight: .medium))
          .lineLimit(1)
          .truncationMode(.tail)
      }
      .frame(width: iconSize.gridTileWidth, height: iconSize.gridTileHeight)
      .background(
        .primary.opacity(hovered ? 0.11 : 0.048),
        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(.primary.opacity(hovered ? 0.14 : 0.04), lineWidth: 0.75)
      )
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(TilePressStyle(animate: animate))
    .onHover(perform: onHoverChanged)
    .help(item.title.isEmpty ? item.name : "\(item.name) · \(item.title)")
    .accessibilityLabel("打开 \(label) 菜单")
  }
}

private struct BarTile: View {
  let item: Extra
  let label: String
  let iconSize: IconSize
  let liveIcon: NSImage?
  let tileWidth: CGFloat
  let showLabel: Bool
  let animate: Bool
  let hovered: Bool
  let onHoverChanged: (Bool) -> Void
  let action: () -> Void

  var body: some View {
    let height = iconSize.barTileHeight(showLabel: showLabel)
    Button(action: action) {
      VStack(spacing: 3) {
        if let liveIcon {
          Image(nsImage: liveIcon)
            .interpolation(.high)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: tileWidth - 10, maxHeight: iconSize.barIconDimension)
            .frame(height: iconSize.barIconDimension)
        } else {
          AppImage(pid: item.pid, size: iconSize.barIconDimension)
            .shadow(color: .black.opacity(0.14), radius: 1.5, y: 1)
        }
        if showLabel {
          Text(label)
            .font(.system(size: 9.5, weight: .medium))
            .lineLimit(1)
            .truncationMode(.tail)
        }
      }
      .frame(width: tileWidth, height: height)
      .background(
        .primary.opacity(hovered ? 0.13 : 0.04),
        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(.primary.opacity(hovered ? 0.15 : 0.0), lineWidth: 0.75)
      )
      .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
    .buttonStyle(TilePressStyle(animate: animate))
    .onHover(perform: onHoverChanged)
    .help(item.title.isEmpty ? item.name : "\(item.name) · \(item.title)")
    .accessibilityLabel("打开 \(label) 菜单")
  }
}

private struct RowHoverBackground: View {
  let hovered: Bool
  var body: some View {
    RoundedRectangle(cornerRadius: 8, style: .continuous)
      .fill(.primary.opacity(hovered ? 0.065 : 0.0))
  }
}

private struct ManagerRow: View {
  let id: String
  let selected: Bool
  let entry: Extra?
  let hovered: Bool
  let canMoveUp: Bool
  let canMoveDown: Bool
  let onMoveUp: () -> Void
  let onMoveDown: () -> Void
  let onToggle: () -> Void
  let onHoverChanged: (Bool) -> Void

  var body: some View {
    HStack(spacing: 8) {
      AppImage(pid: entry?.pid ?? -1, size: 22)
      Text(entry?.name ?? id).lineLimit(1).truncationMode(.middle).help(id)
      if entry == nil { Text("离线").font(.caption).foregroundStyle(.secondary) }
      Spacer()
      if selected {
        Button(action: onMoveUp) { Image(systemName: "chevron.up") }
          .disabled(!canMoveUp).help("上移")
        Button(action: onMoveDown) { Image(systemName: "chevron.down") }
          .disabled(!canMoveDown).help("下移")
      }
      Button(action: onToggle) {
        Image(systemName: selected ? "minus.circle" : "plus.circle.fill")
          .font(.system(size: 16))
          .foregroundStyle(selected ? Color.secondary : Color.accentColor)
      }.help(selected ? "移出面板" : "添加到面板")
    }
    .buttonStyle(.borderless)
    .frame(height: 30)
    .padding(.horizontal, 6)
    .background(RowHoverBackground(hovered: hovered))
    .onHover(perform: onHoverChanged)
  }
}

struct AppImage: View {
  let pid: pid_t
  let size: CGFloat
  var body: some View {
    Group {
      if pid > 0, let image = NSRunningApplication(processIdentifier: pid)?.icon {
        Image(nsImage: image).resizable()
      } else {
        Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
      }
    }.frame(width: size, height: size)
  }
}

struct Panel: View {
  @ObservedObject var store: Store

  private var isBarMode: Bool {
    store.trusted && !store.editing && !store.chosen.isEmpty && store.appearance.panelStyle == .bar
  }

  private func barTileWidth(for item: Extra) -> CGFloat {
    let img = store.liveIcon(for: item)
    let ratio = img.map { $0.size.width / max(1, $0.size.height) }
    return store.appearance.iconSize.barTileWidth(
      showLabel: store.appearance.barShowLabels, imageAspectRatio: ratio)
  }

  private var panelWidth: CGFloat {
    if isBarMode {
      let widths = store.chosen.map { barTileWidth(for: $0) }
      return store.appearance.barPanelWidth(tileWidths: widths, maxWidth: store.barMaxWidth)
    }
    if store.editing || !store.trusted || store.chosen.isEmpty {
      return AppearanceConfig.managerWidth
    }
    return store.appearance.gridPanelWidth()
  }

  private func label(for item: Extra, in items: [Extra]) -> String {
    let group = items.filter { $0.bundle == item.bundle }
    let rank = (group.firstIndex(of: item) ?? 0) + 1
    return group.count == 1 ? item.name : "\(item.name) \(rank)"
  }

  var body: some View {
    Group {
      if isBarMode {
        barPanel
      } else {
        cardPanel
      }
    }
    .frame(width: panelWidth)
    .animation(
      store.appearance.animateTransitions ? .snappy(duration: 0.2) : nil,
      value: store.appearance.panelStyle
    )
    .animation(
      store.appearance.animateTransitions ? .snappy(duration: 0.2) : nil,
      value: store.editing
    )
    .animation(
      store.appearance.animateTransitions ? .snappy(duration: 0.18) : nil,
      value: store.managerTab
    )
  }

  private var barPanel: some View {
    let selected = store.chosen
    return VStack(spacing: 0) {
      HStack(spacing: 6) {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 4) {
            ForEach(selected) { item in
              BarTile(
                item: item,
                label: label(for: item, in: selected),
                iconSize: store.appearance.iconSize,
                liveIcon: store.liveIcon(for: item),
                tileWidth: barTileWidth(for: item),
                showLabel: store.appearance.barShowLabels,
                animate: store.appearance.animateTransitions,
                hovered: store.hoveredTileID == item.id,
                onHoverChanged: { inside in
                  let update = {
                    if inside {
                      store.hoveredTileID = item.id
                    } else if store.hoveredTileID == item.id {
                      store.hoveredTileID = nil
                    }
                  }
                  if store.appearance.animateTransitions {
                    withAnimation(.easeOut(duration: 0.12), update)
                  } else {
                    update()
                  }
                }
              ) {
                store.press(item)
              }
            }
          }
          .padding(.vertical, 2)
        }
        Divider().frame(height: 22)
        HStack(spacing: 4) {
          Button {
            store.setEnabled(!store.enabled)
          } label: {
            Image(systemName: store.enabled ? "eye.slash.fill" : "eye")
              .foregroundStyle(store.active ? Color.accentColor : Color.secondary)
              .frame(width: 24, height: 24)
              .contentShape(Rectangle())
          }
          .disabled(!store.enabled && !store.canEnable)
          .help(store.enabled ? "全部显示" : "开启收纳")

          Button {
            store.setPanelStyle(.grid)
          } label: {
            Image(systemName: "square.grid.2x2")
              .foregroundStyle(.secondary)
              .frame(width: 24, height: 24)
              .contentShape(Rectangle())
          }
          .help("切换为网格模式")

          Button {
            store.managerTab = .apps
            store.editing = true
          } label: {
            Image(systemName: "slider.horizontal.3")
              .foregroundStyle(.secondary)
              .frame(width: 24, height: 24)
              .contentShape(Rectangle())
          }
          .help("管理与设置")
        }
        .buttonStyle(.borderless)
      }
      .padding(.horizontal, 10)
      .frame(height: store.appearance.barPanelHeight())

      if let message = store.message {
        Divider()
        HStack(spacing: 6) {
          Text(message).font(.caption).fixedSize(horizontal: false, vertical: true)
          Spacer()
          Button {
            store.message = nil
          } label: {
            Image(systemName: "xmark").font(.caption2)
          }.buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.orange.opacity(0.12))
      }

      if let note = store.caution {
        Divider()
        Text(note)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
      }
    }
  }

  private var cardPanel: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Image(systemName: headerSymbol).foregroundStyle(Color.accentColor)
        Text(headerTitle).font(.headline)
        if store.scanning { ProgressView().controlSize(.mini) }
        Spacer()
        if store.trusted {
          if !store.editing {
            if store.appearance.captureLiveIcons && store.screenCaptureGranted {
              Button {
                store.recaptureLiveIcons()
              } label: {
                Image(systemName: "camera.viewfinder")
              }
              .buttonStyle(.borderless)
              .disabled(store.capturingIcons)
              .help("捕获最新菜单栏图标")
            }
            Button {
              store.setPanelStyle(.bar)
            } label: {
              Image(systemName: "rectangle.split.3x1")
            }
            .buttonStyle(.borderless)
            .help("切换为横条模式")
          }
          Button {
            store.refresh()
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .buttonStyle(.borderless)
          .help("重新扫描菜单栏")
          Button(store.editing ? "完成" : "管理") {
            store.editing.toggle()
          }
          .controlSize(.small)
        }
      }
      .padding(.horizontal, 16)
      .frame(height: 48)

      Divider()

      if let message = store.message {
        HStack {
          Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
          Spacer()
          Button {
            store.message = nil
          } label: {
            Image(systemName: "xmark")
          }.buttonStyle(.plain)
        }
        .padding(12)
        .background(.orange.opacity(0.12))
      }

      if !store.trusted {
        welcome
      } else if store.editing {
        manager
      } else if store.chosen.isEmpty {
        VStack(spacing: 12) {
          Image(systemName: "square.grid.2x2").font(.system(size: 29)).foregroundStyle(.secondary)
          Text(store.layout.order.isEmpty ? "把不常用的图标放进这里" : "收纳的应用尚未就绪").font(.headline)
          Button("选择应用") {
            store.managerTab = .apps
            store.editing = true
          }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
      } else {
        let selected = store.chosen
        let cols = AppearanceConfig.clampColumns(store.appearance.gridColumns)
        ScrollView {
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.fixed(store.appearance.iconSize.gridTileWidth), spacing: 6),
              count: cols
            ),
            spacing: 6
          ) {
            ForEach(selected) { item in
              Tile(
                item: item,
                label: label(for: item, in: selected),
                iconSize: store.appearance.iconSize,
                liveIcon: store.liveIcon(for: item),
                animate: store.appearance.animateTransitions,
                hovered: store.hoveredTileID == item.id,
                onHoverChanged: { inside in
                  let update = {
                    if inside {
                      store.hoveredTileID = item.id
                    } else if store.hoveredTileID == item.id {
                      store.hoveredTileID = nil
                    }
                  }
                  if store.appearance.animateTransitions {
                    withAnimation(.easeOut(duration: 0.12), update)
                  } else {
                    update()
                  }
                }
              ) {
                store.press(item)
              }
            }
          }
          .padding(.vertical, 10)
          .padding(.horizontal, 16)
        }
        .frame(height: store.appearance.gridScrollHeight(itemCount: selected.count))
      }

      if store.trusted, let note = store.caution {
        Text(note)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(12)
      }

      Divider()

      HStack(spacing: 8) {
        if store.trusted {
          if store.enabled {
            Button("全部显示") { store.setEnabled(false) }.controlSize(.small)
            statusIndicator(
              color: store.active ? .green : .orange,
              text: store.active ? "已收纳 · \(store.hiddenCount)" : "等待中"
            )
          } else {
            Button("开启收纳") { store.setEnabled(true) }
              .controlSize(.small)
              .buttonStyle(.borderedProminent)
              .disabled(!store.canEnable)
            statusIndicator(color: .secondary.opacity(0.5), text: "仅面板")
          }
        } else {
          Button("重新检查权限") { store.refresh() }.buttonStyle(.link)
        }
        Spacer()
        Button("退出") { NSApp.terminate(nil) }.buttonStyle(.borderless)
      }
      .padding(.horizontal, 16)
      .frame(height: 44)
    }
  }

  private var headerTitle: String {
    guard store.editing else { return "FoldBar" }
    return store.managerTab == .apps ? "管理图标" : "外观与行为"
  }

  private var headerSymbol: String {
    if store.editing && store.managerTab == .appearance { return "paintpalette.fill" }
    return "square.grid.2x2.fill"
  }

  private func statusIndicator(color: Color, text: String) -> some View {
    HStack(spacing: 5) {
      Circle().fill(color).frame(width: 6, height: 6)
      Text(text).font(.caption).foregroundStyle(.secondary)
    }
  }

  private var welcome: some View {
    VStack(spacing: 12) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60, height: 60)
      Text("一个箭头，收好菜单栏").font(.system(size: 17, weight: .semibold))
      Text(
        store.installed
          ? "用辅助功能查找和点击菜单栏图标。\n不录屏，不联网，不读取菜单内容。" : "先将 FoldBar.app 放进「应用程序」，\n再打开它并允许辅助功能。"
      )
      .multilineTextAlignment(.center)
      .foregroundStyle(.secondary)
      .lineSpacing(3)
      if store.installed {
        Button("打开辅助功能设置") { MenuAccess.request() }.buttonStyle(.borderedProminent)
      }
    }
    .padding(.vertical, 24)
    .frame(maxWidth: .infinity)
  }

  private var manager: some View {
    VStack(spacing: 0) {
      Picker("", selection: $store.managerTab) {
        Text("应用").tag(ManagerTab.apps)
        Text("外观").tag(ManagerTab.appearance)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .padding(.horizontal, 14)
      .padding(.vertical, 10)

      Divider()

      if store.managerTab == .apps {
        appsTab
      } else {
        appearanceTab
      }
    }
  }

  private var appsTab: some View {
    let list = store.entries
    let picked = store.layout.order
    let available = list.reduce(into: [String]()) { ids, e in
      if !ids.contains(e.bundle) && !picked.contains(e.bundle) { ids.append(e.bundle) }
    }
    return ScrollView {
      VStack(spacing: 3) {
        if !picked.isEmpty {
          section("面板内 · \(picked.count) 个应用")
          ForEach(picked, id: \.self) { id in
            ManagerRow(
              id: id,
              selected: true,
              entry: store.entries.first { $0.bundle == id },
              hovered: store.hoveredRowID == id,
              canMoveUp: store.layout.order.first != id,
              canMoveDown: store.layout.order.last != id,
              onMoveUp: { store.move(id, -1) },
              onMoveDown: { store.move(id, 1) },
              onToggle: { store.toggle(id) },
              onHoverChanged: { inside in
                if inside {
                  store.hoveredRowID = id
                } else if store.hoveredRowID == id {
                  store.hoveredRowID = nil
                }
              }
            )
          }
        }
        section("可添加的菜单栏应用")
        if available.isEmpty {
          Text(store.scanning ? "正在查找…" : "没有其他可添加的应用")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(8)
        }
        ForEach(available, id: \.self) { id in
          ManagerRow(
            id: id,
            selected: false,
            entry: store.entries.first { $0.bundle == id },
            hovered: store.hoveredRowID == id,
            canMoveUp: false,
            canMoveDown: false,
            onMoveUp: {},
            onMoveDown: {},
            onToggle: { store.toggle(id) },
            onHoverChanged: { inside in
              if inside {
                store.hoveredRowID = id
              } else if store.hoveredRowID == id {
                store.hoveredRowID = nil
              }
            }
          )
        }
      }
      .padding(.horizontal, 12)
      .padding(.bottom, 10)
    }
    .frame(height: 236)
  }

  private var appearanceTab: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 8) {
          section("面板形态")
          settingRow("布局模式") {
            Picker(
              "",
              selection: Binding(get: { store.appearance.panelStyle }, set: store.setPanelStyle)
            ) {
              ForEach(PanelStyle.allCases, id: \.self) { style in
                Text(style.title).tag(style)
              }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 160)
          }
          settingRow("图标大小") {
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
            .frame(width: 136)
          }
          switch store.appearance.panelStyle {
          case .grid:
            settingRow("网格列数") {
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
              .frame(width: 136)
            }
          case .bar:
            Toggle(
              "横条显示应用名称",
              isOn: Binding(get: { store.appearance.barShowLabels }, set: store.setBarShowLabels)
            )
          case .swap:
            Text("点击菜单栏图标（或滚轮）将在「常驻图标」与「收纳图标」之间原地翻页切换，无需录屏、100% 实时原生图标。右键图标可随时打开管理页或面板。")
              .font(.caption)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

        Divider()

        VStack(alignment: .leading, spacing: 8) {
          section("菜单栏图标")
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6
          ) {
            ForEach(MenuBarIcon.allCases, id: \.self) { icon in
              let isSelected = store.appearance.menuBarIcon == icon
              Button {
                store.setMenuBarIcon(icon)
              } label: {
                VStack(spacing: 4) {
                  Image(systemName: icon.symbolName(isOpen: false, isActive: store.active))
                    .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                    .frame(height: 18)
                  Text(icon.title).font(.system(size: 10.5))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                  isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045),
                  in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                      isSelected ? Color.accentColor : Color.primary.opacity(0.06),
                      lineWidth: isSelected ? 1.25 : 0.75
                    )
                )
              }
              .buttonStyle(.plain)
            }
          }
          Toggle(
            "菜单栏显示收纳数量",
            isOn: Binding(get: { store.appearance.showCountBadge }, set: store.setShowCountBadge)
          )
        }

        Divider()

        VStack(alignment: .leading, spacing: 8) {
          section("真实图标与系统状态")
          Toggle(
            "显示真实菜单栏图标（需屏幕录制）",
            isOn: Binding(
              get: { store.appearance.captureLiveIcons }, set: store.setCaptureLiveIcons)
          )
          if store.appearance.captureLiveIcons {
            HStack(spacing: 6) {
              Circle()
                .fill(store.screenCaptureGranted ? Color.green : Color.orange)
                .frame(width: 6, height: 6)
              Text(store.screenCaptureGranted ? "屏幕录制已授权" : "未授权屏幕录制")
                .font(.caption)
                .foregroundStyle(.secondary)
              Spacer()
              if store.screenCaptureGranted {
                Button(store.capturingIcons ? "捕获中…" : "立即捕获") {
                  store.recaptureLiveIcons()
                }
                .controlSize(.mini)
                .disabled(store.capturingIcons)
              } else {
                Button("前往授权") {
                  ScreenCaptureAccess.request()
                }
                .controlSize(.mini)
                .buttonStyle(.borderedProminent)
              }
            }
          }
          Toggle(
            "收纳时在菜单栏代显勿扰/专注模式",
            isOn: Binding(get: { store.appearance.showFocusProxy }, set: store.setShowFocusProxy)
          )
          Text("隐藏期间系统不绘制被隐藏图标，FoldBar 会在收纳前捕获真实图标；专注模式受系统接口限制会暂时隐藏，开启代显后将在菜单栏补充提示。")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        Divider()

        VStack(alignment: .leading, spacing: 8) {
          section("交互与动画")
          Toggle(
            "平滑展开与切换动画",
            isOn: Binding(
              get: { store.appearance.animateTransitions }, set: store.setAnimateTransitions)
          )
          Toggle(
            "在菜单栏右侧滚动展开",
            isOn: Binding(get: { store.scroll }, set: store.setScroll)
          )
          Toggle(
            store.isSwapMode ? "闲置 10 秒后自动切回常驻页" : "闲置 15 秒后收起",
            isOn: Binding(get: { store.autoClose }, set: store.setClose)
          )
        }

        Text("收纳使用非公开接口。专注模式等系统图标可能消失，点「全部显示」或退出即可恢复。")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .toggleStyle(.switch)
      .controlSize(.small)
      .padding(.horizontal, 16)
      .padding(.bottom, 12)
    }
    .frame(height: 268)
  }

  private func settingRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content)
    -> some View
  {
    HStack {
      Text(label).font(.callout)
      Spacer()
      content()
    }
  }

  private func section(_ title: String) -> some View {
    Text(title)
      .font(.caption.weight(.medium))
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.top, 6)
      .padding(.bottom, 2)
  }
}
