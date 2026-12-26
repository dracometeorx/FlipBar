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

  // MARK: - Icons (Multi-Page Classification & Ordering)

  private var iconsSection: some View {
    let query = store.settingsSearchText
    let currentBucket = store.selectedBucket
    let bucketApps = store.layout.apps(in: currentBucket)
    let bucketFiltered = bucketApps.filter { id in
      let name = store.entries.first { $0.bundle == id }?.name ?? id
      return IconFilter.matches(name: name, bundle: id, query: query)
    }

    let explicitAll = store.layout.allExplicitIDs()
    let runningUnique = store.entries.reduce(into: [String]()) { ids, entry in
      if !ids.contains(entry.bundle) { ids.append(entry.bundle) }
    }
    let implicitPage1 = runningUnique.filter { !explicitAll.contains($0) }
    let implicitPage1Filtered = implicitPage1.filter { id in
      let name = store.entries.first { $0.bundle == id }?.name ?? id
      return IconFilter.matches(name: name, bundle: id, query: query)
    }

    let outsideCurrentBucket = runningUnique.filter { id in
      !bucketApps.contains(id) && !(currentBucket == .page(0) && !explicitAll.contains(id))
    }
    let outsideFiltered = outsideCurrentBucket.filter { id in
      let name = store.entries.first { $0.bundle == id }?.name ?? id
      return IconFilter.matches(name: name, bundle: id, query: query)
    }

    return VStack(alignment: .leading, spacing: 14) {
      if !store.trusted {
        settingsCard {
          HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
              .font(.system(size: 20))
              .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
              Text("需要辅助功能权限")
                .font(.headline)
              Text("授权后 FoldBar 才能扫描、分类并排序第三方菜单栏应用图标。")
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
        .background(
          Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )

        Button {
          store.addPage()
        } label: {
          Label("新建页面", systemImage: "plus")
        }
        .controlSize(.regular)
      }

      // Bucket selector bar
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          bucketTabPill(
            bucket: .alwaysVisible,
            title: "常驻（右侧）",
            symbol: "pin.fill",
            count: store.layout.alwaysVisible.count,
            isLivePage: false
          )
          ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
            let extraCount = idx == 0 ? implicitPage1.count : 0
            bucketTabPill(
              bucket: .page(idx),
              title: page.name,
              symbol: "rectangle.stack",
              count: page.apps.count + extraCount,
              isLivePage: store.enabled && store.activePageIndex == idx
            )
          }
          bucketTabPill(
            bucket: .alwaysHidden,
            title: "始终隐藏",
            symbol: "eye.slash.fill",
            count: store.layout.alwaysHidden.count,
            isLivePage: false
          )
        }
        .padding(.vertical, 2)
      }

      // Selected bucket detail & actions
      settingsCard {
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 8) {
            Text(bucketTitle(currentBucket))
              .font(.system(size: 14.5, weight: .semibold))
            Spacer()
            if case .page(let idx) = currentBucket {
              if store.renamingPageIndex == idx {
                TextField("页面名称", text: $store.pageNameDraft)
                  .textFieldStyle(.roundedBorder)
                  .frame(width: 120)
                Button("保存") {
                  store.renamePage(at: idx, to: store.pageNameDraft)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                Button("取消") {
                  store.renamingPageIndex = nil
                }
                .controlSize(.small)
              } else {
                Button("重命名") {
                  store.renamingPageIndex = idx
                  store.pageNameDraft = store.layout.pages[idx].name
                }
                .controlSize(.small)
                if store.layout.pages.count > 2 {
                  Button("删除页面") {
                    store.removePage(at: idx)
                  }
                  .controlSize(.small)
                  .foregroundStyle(.red)
                }
              }
            }
          }

          Text(bucketDescription(currentBucket))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

          if canShowReorderButton(for: currentBucket) {
            HStack(spacing: 8) {
              Button {
                let targetPage: Int
                if case .page(let idx) = currentBucket {
                  targetPage = idx
                } else {
                  targetPage = store.activePageIndex
                }
                store.applyMenuBarOrder(forPage: targetPage)
              } label: {
                Label(
                  currentBucket == .alwaysVisible ? "应用常驻排序到菜单栏" : "应用本页排序到菜单栏",
                  systemImage: "arrow.left.arrow.right"
                )
              }
              .controlSize(.small)
              .buttonStyle(.borderedProminent)
              .disabled(store.reordering || !store.enabled || !store.canEnable || !store.trusted)

              if store.reordering {
                ProgressView().controlSize(.mini)
              }

              if let note = store.reorderMessage {
                Text(note)
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(2)
              } else if !store.enabled {
                Text("开启收纳后即可执行排序")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            }
          }

          Divider()

          if bucketFiltered.isEmpty {
            Text(
              bucketApps.isEmpty
                ? "此分组暂时没有应用，可从下方列表快速添加或通过右侧菜单移入。"
                : "没有匹配当前搜索的应用。"
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
          } else {
            VStack(spacing: 2) {
              ForEach(Array(bucketFiltered.enumerated()), id: \.element) { offset, id in
                let rank = (bucketApps.firstIndex(of: id) ?? offset) + 1
                bucketAppRow(
                  id: id,
                  bucket: currentBucket,
                  rank: rank,
                  canMoveUp: bucketApps.first != id,
                  canMoveDown: bucketApps.last != id,
                  isImplicitDefault: false
                )
                if offset < bucketFiltered.count - 1 {
                  Divider().padding(.leading, 48)
                }
              }
            }
          }

          if currentBucket == .page(0) && !implicitPage1Filtered.isEmpty {
            Divider().padding(.top, 4)
            Text("未手动分类的运行中应用（默认显示在第 1 页，点击「加入排序」可固定位置）")
              .font(.caption)
              .foregroundStyle(.secondary)
              .padding(.top, 2)
            VStack(spacing: 2) {
              ForEach(Array(implicitPage1Filtered.enumerated()), id: \.element) { offset, id in
                bucketAppRow(
                  id: id,
                  bucket: .page(0),
                  rank: nil,
                  canMoveUp: false,
                  canMoveDown: false,
                  isImplicitDefault: true
                )
                if offset < implicitPage1Filtered.count - 1 {
                  Divider().padding(.leading, 40)
                }
              }
            }
          }
        }
      }

      if canShowReorderButton(for: currentBucket) {
        let resolvedItems = store.resolvedItems(for: currentBucket)
        if !resolvedItems.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              sectionTitle("菜单栏从左到右排布（支持子图标独立排序）")
              Spacer()
              Button {
                store.syncOrderFromMenuBar(for: currentBucket)
              } label: {
                Label("读取当前顺序", systemImage: "arrow.down.to.line")
              }
              .controlSize(.small)
              .disabled(!store.trusted || store.reordering)
            }
            settingsCard {
              VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(resolvedItems.enumerated()), id: \.element.key) { offset, item in
                  itemOrderRow(
                    item: item,
                    bucket: currentBucket,
                    rank: offset + 1,
                    canMoveUp: offset > 0,
                    canMoveDown: offset < resolvedItems.count - 1
                  )
                  if offset < resolvedItems.count - 1 {
                    Divider().padding(.leading, 48)
                  }
                }
                if case .page = currentBucket, !store.layout.alwaysVisible.isEmpty {
                  Divider().padding(.top, 4)
                  let pinnedPreview = store.resolvedItems(for: .alwaysVisible)
                    .map(\.displayName)
                    .joined(separator: " → ")
                  HStack(spacing: 6) {
                    Image(systemName: "pin.fill")
                      .font(.system(size: 10))
                      .foregroundStyle(.secondary)
                    Text("右侧固定常驻：\(pinnedPreview)")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                      .lineLimit(2)
                  }
                  .padding(.top, 4)
                }
              }
            }
          }
        }
      }

      if !outsideFiltered.isEmpty || (query.isEmpty && !outsideCurrentBucket.isEmpty) {
        VStack(alignment: .leading, spacing: 8) {
          sectionTitle("快速移入「\(bucketShortTitle(currentBucket))」（\(outsideFiltered.count)）")
          settingsCard {
            VStack(spacing: 2) {
              ForEach(Array(outsideFiltered.enumerated()), id: \.element) { offset, id in
                quickAssignRow(id: id, targetBucket: currentBucket)
                if offset < outsideFiltered.count - 1 {
                  Divider().padding(.leading, 40)
                }
              }
            }
          }
        }
      }

      Text("排序说明：执行「应用排序到菜单栏」时 FoldBar 会模拟原生 ⌘ + 拖动，常驻图标统一固定在菜单栏右侧，完成后自动恢复鼠标位置。")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func canShowReorderButton(for bucket: IconBucket) -> Bool {
    switch bucket {
    case .alwaysVisible, .page: return true
    case .alwaysHidden: return false
    }
  }

  private func bucketTitle(_ bucket: IconBucket) -> String {
    switch bucket {
    case .alwaysVisible: "常驻（固定右侧）"
    case .page(let idx):
      store.layout.pages.indices.contains(idx) ? store.layout.pages[idx].name : "第 \(idx + 1) 页"
    case .alwaysHidden: "始终隐藏"
    }
  }

  private func bucketShortTitle(_ bucket: IconBucket) -> String {
    switch bucket {
    case .alwaysVisible: "常驻"
    case .page(let idx):
      store.layout.pages.indices.contains(idx) ? store.layout.pages[idx].name : "第 \(idx + 1) 页"
    case .alwaysHidden: "始终隐藏"
    }
  }

  private func bucketDescription(_ bucket: IconBucket) -> String {
    switch bucket {
    case .alwaysVisible:
      return "每一页都会显示，并统一固定在菜单栏右侧（列表从上到下对应从左到右）。"
    case .page(0):
      return "默认显示的页面，闲置后自动回到这里。列表顺序从上到下对应菜单栏从左到右，常驻图标紧接在其右侧。"
    case .page(let idx):
      let name = store.layout.pages.indices.contains(idx) ? store.layout.pages[idx].name : "该页"
      return "翻页到「\(name)」时显示（连同常驻图标）。列表从上到下对应从左到右。"
    case .alwaysHidden:
      return "常规翻页的每一页都不显示，仅在点击「全部显示」时才会出现在菜单栏。"
    }
  }

  private func bucketTabPill(
    bucket: IconBucket,
    title: String,
    symbol: String,
    count: Int,
    isLivePage: Bool
  ) -> some View {
    let selected = store.selectedBucket == bucket
    return Button {
      store.selectedBucket = bucket
      store.renamingPageIndex = nil
    } label: {
      HStack(spacing: 5) {
        if isLivePage {
          Circle().fill(Color.green).frame(width: 6, height: 6)
        }
        Image(systemName: symbol)
          .font(.system(size: 11, weight: .medium))
        Text(title)
          .font(.system(size: 12, weight: selected ? .semibold : .regular))
        Text("\(count)")
          .font(.system(size: 10.5, weight: .medium, design: .monospaced))
          .foregroundStyle(selected ? Color.accentColor : Color.secondary)
          .padding(.horizontal, 5)
          .padding(.vertical, 1)
          .background(
            selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06),
            in: Capsule()
          )
      }
      .foregroundStyle(selected ? Color.accentColor : Color.primary.opacity(0.82))
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(
        selected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.04),
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(
            selected ? Color.accentColor : Color.primary.opacity(0.08),
            lineWidth: selected ? 1.25 : 0.75
          )
      )
    }
    .buttonStyle(.plain)
  }

  private func bucketAppRow(
    id: String,
    bucket: IconBucket,
    rank: Int?,
    canMoveUp: Bool,
    canMoveDown: Bool,
    isImplicitDefault: Bool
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
          if isImplicitDefault {
            badgePill("默认", color: .secondary)
          }
        }
        Text(id)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
        if count > 1 {
          let subNames = store.subItems(for: id)
            .map { $0.subLabel.isEmpty ? "图标 \($0.index + 1)" : $0.subLabel }
            .joined(separator: " · ")
          Text("子图标：\(subNames)（同应用同步切页，可在下方单独排顺序）")
            .font(.system(size: 10))
            .foregroundStyle(Color.accentColor.opacity(0.9))
            .lineLimit(2)
        }
      }
      Spacer()
      if isImplicitDefault {
        Button("加入排序") {
          store.assign(id, to: .page(0))
        }
        .controlSize(.small)
      } else {
        Button {
          store.move(id, in: bucket, by: -1)
        } label: {
          Image(systemName: "chevron.up")
        }
        .buttonStyle(.borderless)
        .disabled(!canMoveUp)
        .help("向左/上移")

        Button {
          store.move(id, in: bucket, by: 1)
        } label: {
          Image(systemName: "chevron.down")
        }
        .buttonStyle(.borderless)
        .disabled(!canMoveDown)
        .help("向右/下移")
      }
      bucketSwitcherMenu(id: id, current: bucket)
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

  private func itemOrderRow(
    item: ItemDescriptor,
    bucket: IconBucket,
    rank: Int,
    canMoveUp: Bool,
    canMoveDown: Bool
  ) -> some View {
    let entry = store.entries.first { $0.bundle == item.bundle }
    let isHovered = store.hoveredRowID == "ord-\(item.key)"
    return HStack(spacing: 10) {
      Text("左 \(rank)")
        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
        .foregroundStyle(.secondary)
        .frame(width: 34, alignment: .trailing)
      AppImage(pid: entry?.pid ?? -1, size: 20)
      HStack(spacing: 6) {
        Text(item.displayName)
          .font(.system(size: 12.5, weight: .medium))
          .lineLimit(1)
          .truncationMode(.middle)
        if !item.subLabel.isEmpty {
          badgePill("子图标", color: .blue)
        }
        if item.frame == nil {
          badgePill("未显示", color: .secondary)
        }
      }
      Spacer()
      Button {
        store.moveItem(item.key, in: bucket, by: -1)
      } label: {
        Image(systemName: "chevron.up")
      }
      .buttonStyle(.borderless)
      .disabled(!canMoveUp)
      .help("向左移")

      Button {
        store.moveItem(item.key, in: bucket, by: 1)
      } label: {
        Image(systemName: "chevron.down")
      }
      .buttonStyle(.borderless)
      .disabled(!canMoveDown)
      .help("向右移")
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .background(
      isHovered ? Color.primary.opacity(0.055) : Color.clear,
      in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
    .onHover { inside in
      if inside {
        store.hoveredRowID = "ord-\(item.key)"
      } else if store.hoveredRowID == "ord-\(item.key)" {
        store.hoveredRowID = nil
      }
    }
  }

  private func quickAssignRow(id: String, targetBucket: IconBucket) -> some View {
    let entry = store.entries.first { $0.bundle == id }
    let existingBucket = store.layout.bucket(of: id)
    let isHovered = store.hoveredRowID == "q-\(id)"

    return HStack(spacing: 10) {
      AppImage(pid: entry?.pid ?? -1, size: 22)
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 6) {
          Text(entry?.name ?? id)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .truncationMode(.middle)
          badgePill(bucketShortTitle(existingBucket), color: .secondary)
        }
        Text(id)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
      Spacer()
      Button {
        store.assign(id, to: targetBucket)
      } label: {
        Label("移入", systemImage: "plus.circle.fill")
          .font(.callout.weight(.medium))
      }
      .buttonStyle(.borderless)
      .foregroundStyle(Color.accentColor)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .background(
      isHovered ? Color.primary.opacity(0.055) : Color.clear,
      in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
    .onHover { inside in
      if inside {
        store.hoveredRowID = "q-\(id)"
      } else if store.hoveredRowID == "q-\(id)" {
        store.hoveredRowID = nil
      }
    }
  }

  private func bucketSwitcherMenu(id: String, current: IconBucket) -> some View {
    Menu {
      Button {
        store.assign(id, to: .alwaysVisible)
      } label: {
        if current == .alwaysVisible {
          Label("常驻（右侧）", systemImage: "checkmark")
        } else {
          Text("常驻（右侧）")
        }
      }
      Divider()
      ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
        Button {
          store.assign(id, to: .page(idx))
        } label: {
          if current == .page(idx) {
            Label(page.name, systemImage: "checkmark")
          } else {
            Text(page.name)
          }
        }
      }
      Divider()
      Button {
        store.assign(id, to: .alwaysHidden)
      } label: {
        if current == .alwaysHidden {
          Label("始终隐藏", systemImage: "checkmark")
        } else {
          Text("始终隐藏")
        }
      }
    } label: {
      Text("移至")
        .font(.caption)
    }
    .menuStyle(.borderlessButton)
    .fixedSize()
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
