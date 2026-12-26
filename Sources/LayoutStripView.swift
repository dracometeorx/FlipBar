import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarLayoutView: View {
  @ObservedObject var store: Store

  var body: some View {
    let query = store.settingsSearchText
    VStack(alignment: .leading, spacing: 14) {
      Text("拖拽排布你的菜单栏图标")
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(.secondary)

      // Ice-style tip banner
      HStack(spacing: 9) {
        Image(systemName: "lightbulb")
          .font(.system(size: 13))
          .foregroundStyle(.secondary)
        Text("提示：每一页横条即顶部菜单栏的真实顺序，可直接把本页图标插在常驻图标（带 📌）之间；拖入顶部「常驻区」设为常驻，拖出取消常驻。")
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer()
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
      )

      if !store.trusted {
        HStack(spacing: 12) {
          Image(systemName: "hand.raised.fill")
            .font(.system(size: 20))
            .foregroundStyle(.orange)
          VStack(alignment: .leading, spacing: 3) {
            Text("需要辅助功能权限")
              .font(.headline)
            Text("授权后 FoldBar 才能扫描、分类并排序菜单栏图标。")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          Spacer()
          Button("打开系统设置") {
            MenuAccess.request()
          }
          .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.9)
        )
      }

      // Compact action toolbar
      HStack(spacing: 8) {
        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass")
            .foregroundStyle(.secondary)
            .font(.system(size: 12))
          TextField("高亮搜索应用或 Bundle ID…", text: $store.settingsSearchText)
            .textFieldStyle(.plain)
            .font(.callout)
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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )

        Button {
          store.syncCurrentMenuBarOrder()
        } label: {
          Label("读取当前顺序", systemImage: "arrow.down.to.line")
        }
        .controlSize(.small)
        .disabled(!store.trusted || store.reordering)

        Button {
          store.addPage()
        } label: {
          Label("新建页面", systemImage: "plus")
        }
        .controlSize(.small)
        .buttonStyle(.borderedProminent)
      }

      if let note = store.reorderMessage {
        HStack(spacing: 8) {
          if store.reordering {
            ProgressView().controlSize(.mini)
          } else {
            Image(systemName: "info.circle.fill")
              .foregroundStyle(Color.accentColor)
          }
          Text(note)
            .font(.caption)
            .foregroundStyle(.secondary)
          Spacer()
          if !store.reordering {
            Button {
              store.reorderMessage = nil
            } label: {
              Image(systemName: "xmark")
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      }

      // Stacked simulated menu bar strips
      VStack(alignment: .leading, spacing: 18) {
        stripSection(
          bucket: .alwaysVisible,
          title: "常驻区",
          subtitle: "每页必显成员 · 拖入设为常驻，拖出取消常驻",
          tint: Color(red: 0.14, green: 0.56, blue: 0.62),
          showSystemAnchor: true
        )

        ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
          stripSection(
            bucket: .page(idx),
            title: page.name,
            subtitle: idx == 0 ? "默认显示页 · 所见即实际顺序，可与常驻图标自由穿插" : "翻页预览（含常驻图标）· 所见即实际顺序",
            tint: Color(red: 0.16, green: 0.45, blue: 0.72),
            showSystemAnchor: true
          )
        }

        stripSection(
          bucket: .alwaysHidden,
          title: "始终隐藏区",
          subtitle: "仅在点击「全部显示」时出现",
          tint: Color(red: 0.36, green: 0.44, blue: 0.52),
          showSystemAnchor: false
        )
      }
      .padding(.top, 2)

      Text("说明：控制中心与时钟为系统最右侧固定锚点。在任意页内调整常驻图标的相对顺序会自动同步到所有页面；多图标应用（如 Stats）跨区拖拽会整组跟随换页。")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 2)
    }
  }

  private func stripSection(
    bucket: IconBucket,
    title: String,
    subtitle: String,
    tint: Color,
    showSystemAnchor: Bool
  ) -> some View {
    let items = store.stripItems(for: bucket)
    let isDropHere = store.dropTargetBucket == bucket
    let isLivePage: Bool = {
      guard store.enabled, case .page(let idx) = bucket else { return false }
      return store.activePageIndex == idx
    }()

    return VStack(alignment: .leading, spacing: 6) {
      // Strip Header
      HStack(spacing: 8) {
        if isLivePage {
          Circle()
            .fill(Color.green)
            .frame(width: 7, height: 7)
            .help("当前顶部菜单栏正在显示此页")
        }

        if case .page(let idx) = bucket, store.renamingPageIndex == idx {
          TextField("页面名称", text: $store.pageNameDraft)
            .textFieldStyle(.roundedBorder)
            .frame(width: 120)
            .controlSize(.small)
          Button("保存") {
            store.renamePage(at: idx, to: store.pageNameDraft)
          }
          .controlSize(.mini)
          .buttonStyle(.borderedProminent)
          Button("取消") {
            store.renamingPageIndex = nil
          }
          .controlSize(.mini)
        } else {
          Text(title)
            .font(.system(size: 13.5, weight: .semibold))
          Text("\(items.count)")
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.primary.opacity(0.065), in: Capsule())
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }

        Spacer()

        if case .page(let idx) = bucket {
          if store.isSwapMode && store.enabled && store.canEnable {
            if isLivePage {
              Text("当前页")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.green)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.14), in: Capsule())
            } else {
              Button("预览") {
                store.setActivePage(idx)
              }
              .controlSize(.mini)
              .help("立即在顶部菜单栏切到此页")
            }
          }
          Button {
            store.applyMenuBarOrder(forPage: idx)
          } label: {
            Label("应用排序", systemImage: "arrow.left.arrow.right")
          }
          .controlSize(.mini)
          .disabled(store.reordering || !store.enabled || !store.canEnable || !store.trusted)
          .help("通过 ⌘ + 拖动将此页同步到顶部菜单栏")

          if store.renamingPageIndex != idx {
            Button {
              store.renamingPageIndex = idx
              store.pageNameDraft = store.layout.pages[idx].name
            } label: {
              Image(systemName: "pencil")
                .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .help("重命名页面")
          }

          if store.layout.pages.count > 2 {
            Button {
              store.removePage(at: idx)
            } label: {
              Image(systemName: "trash")
                .font(.system(size: 11))
                .foregroundStyle(.red.opacity(0.85))
            }
            .buttonStyle(.borderless)
            .help("删除此页面（应用将移回第 1 页）")
          }
        } else if bucket == .alwaysVisible {
          Button {
            store.applyMenuBarOrder(forPage: store.activePageIndex)
          } label: {
            Label("应用排序", systemImage: "arrow.left.arrow.right")
          }
          .controlSize(.mini)
          .disabled(store.reordering || !store.enabled || !store.canEnable || !store.trusted)
          .help("对齐常驻区（含系统图标与 FoldBar）在顶部菜单栏的顺序")
        }
      }

      // Simulated horizontal menu bar strip (right-aligned, responsive via GeometryReader)
      ZStack {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(
            LinearGradient(
              colors: [
                tint.opacity(isDropHere ? 0.36 : 0.25),
                tint.opacity(isDropHere ? 0.28 : 0.17),
              ],
              startPoint: .leading,
              endPoint: .trailing
            )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
              .strokeBorder(
                isDropHere ? Color.accentColor : Color.primary.opacity(0.14),
                lineWidth: isDropHere ? 2 : 0.85
              )
          )

        GeometryReader { geo in
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
              Spacer(minLength: 10)

              if items.isEmpty {
                Text(isDropHere ? "松开以放入此处" : "拖拽图标到这里")
                  .font(.caption)
                  .foregroundStyle(isDropHere ? Color.primary : Color.secondary)
                  .padding(.horizontal, 8)
              } else {
                ForEach(items, id: \.key) { item in
                  if store.dropTargetBucket == bucket && store.dropTargetKey == item.key {
                    insertionMarker
                  }
                  iconChip(item: item, bucket: bucket)
                }
              }

              if store.dropTargetBucket == bucket && store.dropTargetKey == nil {
                insertionMarker
              }

              if showSystemAnchor {
                systemTrailingAnchor()
              }
            }
            .padding(.horizontal, 10)
            .frame(minWidth: geo.size.width, minHeight: geo.size.height, alignment: .trailing)
          }
        }
      }
      .frame(height: 44)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .onDrop(
        of: [.plainText],
        delegate: StripDropDelegate(store: store, bucket: bucket, beforeKey: nil)
      )
    }
  }

  private var insertionMarker: some View {
    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
      .fill(Color.accentColor)
      .frame(width: 3, height: 24)
      .padding(.horizontal, 1)
  }

  private func systemTrailingAnchor() -> some View {
    HStack(spacing: 6) {
      Rectangle()
        .fill(Color.primary.opacity(0.18))
        .frame(width: 1, height: 20)
        .padding(.horizontal, 3)
      Image(systemName: "switch.2")
        .font(.system(size: 11.5))
      Text("9:41")
        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
    }
    .foregroundStyle(Color.primary.opacity(0.42))
    .padding(.leading, 2)
    .padding(.trailing, 4)
    .help("系统固定右侧锚点（控制中心 · 时钟）")
  }

  private func iconChip(item: ItemDescriptor, bucket: IconBucket) -> some View {
    let entry = store.entries.first { $0.bundle == item.bundle }
    let isSys = item.isSystem || SystemItemInfo.isSystemOrOwn(bundle: item.bundle)
    let actualBucket = store.layout.bucket(of: item.bundle)
    let isPinned = isSys || actualBucket == .alwaysVisible
    let showPinnedCue: Bool = {
      if case .page = bucket { return isPinned }
      return false
    }()
    let running = store.isRunning(bundle: item.bundle)
    let query = store.settingsSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    let hasQuery = !query.isEmpty
    let isMatch = hasQuery && IconFilter.matches(name: item.displayName, bundle: item.bundle, query: query)
    let hovered = store.hoveredRowID == "chip-\(item.key)"
    let isDragging = store.draggingItemKey == item.key && store.draggingSourceBucket == bucket
    let liveImg: NSImage? = isSys
      ? nil
      : store.liveIcon(
        for: entry
          ?? Extra(
            bundle: item.bundle, pid: -1, index: 0, name: item.name, title: item.subLabel,
            itemKey: item.key, subLabel: item.subLabel))
    let fallbackAppIcon: NSImage? = isSys ? nil : store.appIcon(for: item.bundle)
    let itemsInBucket = store.stripItems(for: bucket)
    let pos = itemsInBucket.firstIndex(where: { $0.key == item.key }) ?? 0

    let sysSymbol: String = {
      if item.bundle == Layout.own {
        return store.appearance.menuBarIcon.symbolName(isOpen: false, isActive: false)
      }
      return item.symbolName ?? "macwindow"
    }()
    let showSysText = isSys && item.bundle != Layout.own && (item.symbolName == nil || item.symbolName == "macwindow")
    let pinnedTint = Color(red: 0.14, green: 0.56, blue: 0.62)

    return HStack(spacing: 3) {
      if isSys {
        Image(systemName: sysSymbol)
          .font(.system(size: 13.5, weight: .medium))
          .foregroundStyle(item.bundle == Layout.own ? Color.accentColor : Color.primary)
          .frame(width: 20, height: 20)
        if showSysText {
          Text(String(item.name.prefix(5)))
            .font(.system(size: 9, weight: .medium))
            .lineLimit(1)
        }
      } else {
        if let liveImg {
          Image(nsImage: liveImg)
            .interpolation(.high)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: 26, maxHeight: 18)
            .frame(height: 18)
        } else if let fallbackAppIcon {
          Image(nsImage: fallbackAppIcon)
            .resizable()
            .scaledToFit()
            .frame(width: 20, height: 20)
        } else {
          Image(systemName: "app.dashed")
            .resizable()
            .scaledToFit()
            .frame(width: 18, height: 18)
            .foregroundStyle(.secondary)
        }
        if !item.subLabel.isEmpty {
          Text(String(item.subLabel.prefix(6)))
            .font(.system(size: 9, weight: .medium))
            .lineLimit(1)
        }
      }
    }
    .padding(.horizontal, 5)
    .frame(minWidth: 30, minHeight: 30)
    .frame(height: 30)
    .background(
      isMatch
        ? Color.accentColor.opacity(0.28)
        : (showPinnedCue
          ? pinnedTint.opacity(hovered ? 0.24 : 0.12)
          : (isSys
            ? Color.primary.opacity(hovered ? 0.16 : 0.06)
            : Color.primary.opacity(hovered ? 0.16 : 0.09))),
      in: RoundedRectangle(cornerRadius: 7, style: .continuous)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .strokeBorder(
          isMatch
            ? Color.accentColor
            : (showPinnedCue
              ? pinnedTint.opacity(hovered ? 0.55 : 0.36)
              : (hovered
                ? Color.primary.opacity(0.28)
                : (isSys ? Color.primary.opacity(0.14) : Color.primary.opacity(0.1)))),
          style: running
            ? StrokeStyle(lineWidth: isMatch ? 1.5 : 0.75)
            : StrokeStyle(lineWidth: 0.9, dash: [3, 2])
        )
    )
    .overlay(alignment: .topTrailing) {
      if showPinnedCue {
        Image(systemName: "pin.fill")
          .font(.system(size: 6.5))
          .foregroundStyle(pinnedTint.opacity(0.85))
          .padding(2)
      }
    }
    .opacity(isDragging ? 0.35 : (hasQuery && !isMatch ? 0.25 : (running ? 1.0 : 0.52)))
    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    .onHover { inside in
      if inside {
        store.hoveredRowID = "chip-\(item.key)"
      } else if store.hoveredRowID == "chip-\(item.key)" {
        store.hoveredRowID = nil
      }
    }
    .help(
      isSys
        ? "\(item.name)（系统/常驻）\n左右拖拽调整顺序（全页同步）"
        : (showPinnedCue
          ? "\(item.displayName)（常驻）\n页内拖拽调整穿插位置；从顶部「常驻区」拖出或右键可取消常驻"
          : (running
            ? "\(item.displayName)\n\(item.bundle)\n拖拽排序/换页 · 右键快捷移至"
            : "\(item.displayName)（离线）\n\(item.bundle)\n拖拽排序/换页 · 右键快捷移至"))
    )
    .onDrag {
      store.beginDrag(item.key, from: bucket)
      return NSItemProvider(object: item.key as NSString)
    }
    .onDrop(
      of: [.plainText],
      delegate: StripDropDelegate(store: store, bucket: bucket, beforeKey: item.key)
    )
    .contextMenu {
      Text(item.displayName)
      Divider()
      if bucket != .alwaysHidden {
        Button {
          store.moveItem(item.key, in: bucket, by: -1)
        } label: {
          Label("向左移", systemImage: "arrow.left")
        }
        .disabled(pos <= 0)
        Button {
          store.moveItem(item.key, in: bucket, by: 1)
        } label: {
          Label("向右移", systemImage: "arrow.right")
        }
        .disabled(pos >= itemsInBucket.count - 1)
      }
      if !isSys {
        if bucket != .alwaysHidden { Divider() }
        Button {
          store.assign(item.bundle, to: .alwaysVisible)
        } label: {
          if actualBucket == .alwaysVisible {
            Label("常驻区（全页显示）", systemImage: "checkmark")
          } else {
            Text("移至常驻区（全页显示）")
          }
        }
        Divider()
        ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
          Button {
            store.assign(item.bundle, to: .page(idx))
          } label: {
            if actualBucket == .page(idx) {
              Label(page.name, systemImage: "checkmark")
            } else {
              Text("移至 \(page.name)")
            }
          }
        }
        Divider()
        Button {
          store.assign(item.bundle, to: .alwaysHidden)
        } label: {
          if actualBucket == .alwaysHidden {
            Label("始终隐藏区", systemImage: "checkmark")
          } else {
            Text("移至始终隐藏区")
          }
        }
      }
    }
  }
}

private struct StripDropDelegate: DropDelegate {
  let store: Store
  let bucket: IconBucket
  let beforeKey: String?

  func validateDrop(info: DropInfo) -> Bool {
    MainActor.assumeIsolated {
      store.canDrop(into: bucket)
    }
  }

  func dropEntered(info: DropInfo) {
    MainActor.assumeIsolated {
      guard store.canDrop(into: bucket) else { return }
      store.updateDropTarget(bucket: bucket, beforeKey: beforeKey)
    }
  }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    MainActor.assumeIsolated {
      guard store.draggingItemKey != nil else { return DropProposal(operation: .cancel) }
      guard store.canDrop(into: bucket) else { return DropProposal(operation: .forbidden) }
      store.updateDropTarget(bucket: bucket, beforeKey: beforeKey)
      return DropProposal(operation: .move)
    }
  }

  func dropExited(info: DropInfo) {
    MainActor.assumeIsolated {
      store.clearDropTarget(ifMatching: bucket, key: beforeKey)
    }
  }

  func performDrop(info: DropInfo) -> Bool {
    MainActor.assumeIsolated {
      store.performDrop(into: bucket, before: beforeKey)
    }
  }
}
