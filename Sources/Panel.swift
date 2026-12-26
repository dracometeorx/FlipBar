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
    store.trusted && !store.chosen.isEmpty && store.appearance.panelStyle == .bar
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
    if !store.trusted || store.chosen.isEmpty {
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
            store.openSettings(.icons)
          } label: {
            Image(systemName: "slider.horizontal.3")
              .foregroundStyle(.secondary)
              .frame(width: 24, height: 24)
              .contentShape(Rectangle())
          }
          .help("打开设置")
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
        Image(systemName: "square.grid.2x2.fill").foregroundStyle(Color.accentColor)
        Text("FoldBar").font(.headline)
        if store.scanning { ProgressView().controlSize(.mini) }
        Spacer()
        if store.trusted {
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
          Button {
            store.refresh()
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .buttonStyle(.borderless)
          .help("重新扫描菜单栏")
          Button {
            store.openSettings(.icons)
          } label: {
            Label("设置", systemImage: "gearshape")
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
      } else if store.chosen.isEmpty {
        VStack(spacing: 12) {
          Image(systemName: "square.grid.2x2").font(.system(size: 29)).foregroundStyle(.secondary)
          Text(store.layout.order.isEmpty ? "把不常用的图标放进这里" : "收纳的应用尚未就绪").font(.headline)
          Button("选择应用") {
            store.openSettings(.icons)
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
}
