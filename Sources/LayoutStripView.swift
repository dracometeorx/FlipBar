import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarLayoutView: View {
  @ObservedObject var store: Store

  var body: some View {
    let query = store.settingsSearchText
    VStack(alignment: .leading, spacing: 14) {
      Text(L10n.tr("layout.headline"))
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(.secondary)

      // Ice-style tip banner
      HStack(spacing: 9) {
        Image(systemName: "lightbulb")
          .font(.system(size: 13))
          .foregroundStyle(.secondary)
        Text(L10n.tr("layout.tip"))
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
            Text(L10n.tr("layout.needsAX.title"))
              .font(.headline)
            Text(L10n.tr("layout.needsAX.body"))
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          Spacer()
          Button(L10n.tr("layout.needsAX.button")) {
            store.openPermissionGuide(.accessibility)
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
          TextField(L10n.tr("layout.search.placeholder"), text: $store.settingsSearchText)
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
          Label(L10n.tr("layout.readCurrentOrder"), systemImage: "arrow.down.to.line")
        }
        .controlSize(.small)
        .disabled(!store.trusted || store.reordering)

        Button {
          store.addPage()
        } label: {
          Label(L10n.tr("layout.addPage"), systemImage: "plus")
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
          title: L10n.tr("layout.pinned.title"),
          subtitle: L10n.tr("layout.pinned.subtitle"),
          tint: Color(red: 0.14, green: 0.56, blue: 0.62),
          showSystemAnchor: true
        )

        ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
          stripSection(
            bucket: .page(idx),
            title: page.localizedDisplayName,
            subtitle: idx == 0 ? L10n.tr("layout.page0.subtitle") : L10n.tr("layout.pageN.subtitle"),
            tint: Color(red: 0.16, green: 0.45, blue: 0.72),
            showSystemAnchor: true
          )
        }

        stripSection(
          bucket: .alwaysHidden,
          title: L10n.tr("layout.hidden.title"),
          subtitle: store.layout.ownIconPlacement == .alwaysHidden
            ? L10n.tr("layout.hidden.subtitle.ownHidden")
            : L10n.tr("layout.hidden.subtitle.default"),
          tint: Color(red: 0.36, green: 0.44, blue: 0.52),
          showSystemAnchor: false
        )
      }
      .padding(.top, 2)

      Text(L10n.tr("layout.footer"))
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
            .help(L10n.tr("layout.livePage.help"))
        }

        if case .page(let idx) = bucket, store.renamingPageIndex == idx {
          TextField(L10n.tr("layout.rename.placeholder"), text: $store.pageNameDraft)
            .textFieldStyle(.roundedBorder)
            .frame(width: 120)
            .controlSize(.small)
          Button(L10n.tr("layout.save")) {
            store.renamePage(at: idx, to: store.pageNameDraft)
          }
          .controlSize(.mini)
          .buttonStyle(.borderedProminent)
          Button(L10n.tr("layout.cancel")) {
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
          if store.enabled && store.canEnable {
            if isLivePage {
              Text(L10n.tr("layout.currentPage"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.green)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.14), in: Capsule())
            } else {
              Button(L10n.tr("layout.preview")) {
                store.setActivePage(idx)
              }
              .controlSize(.mini)
              .help(L10n.tr("layout.preview.help"))
            }
          }
          Button {
            store.applyMenuBarOrder(forPage: idx)
          } label: {
            Label(L10n.tr("layout.applyOrder"), systemImage: "arrow.left.arrow.right")
          }
          .controlSize(.mini)
          .disabled(store.reordering || !store.enabled || !store.canEnable || !store.trusted)
          .help(L10n.tr("layout.applyOrder.pageHelp"))

          if store.renamingPageIndex != idx {
            Button {
              store.renamingPageIndex = idx
              store.pageNameDraft = store.layout.pages[idx].localizedDisplayName
            } label: {
              Image(systemName: "pencil")
                .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .help(L10n.tr("layout.rename.help"))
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
            .help(L10n.tr("layout.delete.help"))
          }
        } else if bucket == .alwaysVisible {
          Button {
            store.applyMenuBarOrder(forPage: store.activePageIndex)
          } label: {
            Label(L10n.tr("layout.applyOrder"), systemImage: "arrow.left.arrow.right")
          }
          .controlSize(.mini)
          .disabled(store.reordering || !store.enabled || !store.canEnable || !store.trusted)
          .help(L10n.tr("layout.applyOrder.pinnedHelp"))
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
                Text(isDropHere ? L10n.tr("layout.drop.release") : L10n.tr("layout.drop.dragHere"))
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
    .help(L10n.tr("layout.anchor.help"))
  }

  private func iconChip(item: ItemDescriptor, bucket: IconBucket) -> some View {
    let isOwn = item.bundle == Layout.own
    let isBatteryWidget = item.bundle == Layout.batteryWidget
    let isSys = item.isSystem || SystemItemInfo.isSystemOrOwn(bundle: item.bundle)
    let actualBucket = store.layout.bucket(of: item.bundle)
    let showPinnedCue: Bool = {
      if case .page = bucket { return store.layout.isPinnedKey(item.key) }
      return false
    }()
    let running = store.isRunning(bundle: item.bundle)
    let query = store.settingsSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    let hasQuery = !query.isEmpty
    let isMatch = hasQuery && IconFilter.matches(name: item.displayName, bundle: item.bundle, query: query)
    let hovered = store.hoveredRowID == "chip-\(item.key)"
    let isDragging = store.draggingItemKey == item.key && store.draggingSourceBucket == bucket
    let appIcon: NSImage? = isSys ? nil : store.appIcon(for: item.bundle)
    let itemsInBucket = store.stripItems(for: bucket)
    let pos = itemsInBucket.firstIndex(where: { $0.key == item.key }) ?? 0

    let sysSymbol: String = {
      if item.bundle == Layout.own {
        return store.appearance.menuBarIcon.symbolName(isOpen: false, isActive: false)
      }
      if isBatteryWidget {
        return "battery.100"
      }
      return item.symbolName ?? "macwindow"
    }()
    let showSysText = isSys && !isOwn && !isBatteryWidget && (item.symbolName == nil || item.symbolName == "macwindow")
    let pinnedTint = Color(red: 0.14, green: 0.56, blue: 0.62)

    return HStack(spacing: 3) {
      if isSys {
        Image(systemName: sysSymbol)
          .font(.system(size: 13.5, weight: .medium))
          .foregroundStyle((isOwn || isBatteryWidget) ? Color.accentColor : Color.primary)
          .frame(width: 20, height: 20)
        if showSysText {
          Text(String(item.name.prefix(5)))
            .font(.system(size: 9, weight: .medium))
            .lineLimit(1)
        }
      } else {
        if let appIcon {
          Image(nsImage: appIcon)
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
      isOwn
        ? L10n.tr("layout.chip.help.own")
        : isBatteryWidget
        ? L10n.tr("layout.chip.help.batteryWidget")
        : isSys
        ? L10n.tr("layout.chip.help.sys", item.name)
        : (showPinnedCue
          ? L10n.tr("layout.chip.help.pinned", item.displayName)
          : (running
            ? L10n.tr("layout.chip.help.online", item.displayName, item.bundle)
            : L10n.tr("layout.chip.help.offline", item.displayName, item.bundle)))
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
          Label(L10n.tr("layout.ctx.moveLeft"), systemImage: "arrow.left")
        }
        .disabled(pos <= 0)
        Button {
          store.moveItem(item.key, in: bucket, by: 1)
        } label: {
          Label(L10n.tr("layout.ctx.moveRight"), systemImage: "arrow.right")
        }
        .disabled(pos >= itemsInBucket.count - 1)
      }
      if !isSys || isOwn || isBatteryWidget {
        if bucket != .alwaysHidden { Divider() }
        Button {
          store.assign(item.bundle, to: .alwaysVisible)
        } label: {
          if actualBucket == .alwaysVisible {
            Label(L10n.tr("layout.ctx.pinnedCurrent"), systemImage: "checkmark")
          } else {
            Text(L10n.tr("layout.ctx.moveToPinned"))
          }
        }
        Divider()
        ForEach(Array(store.layout.pages.enumerated()), id: \.element.id) { idx, page in
          Button {
            store.assign(item.bundle, to: .page(idx))
          } label: {
            if actualBucket == .page(idx) {
              Label(page.localizedDisplayName, systemImage: "checkmark")
            } else {
              Text(
                (isOwn || isBatteryWidget)
                  ? L10n.tr("layout.ctx.showOnlyOn", page.localizedDisplayName)
                  : L10n.tr("layout.ctx.moveToPage", page.localizedDisplayName)
              )
            }
          }
        }
        Divider()
        Button {
          store.assign(item.bundle, to: .alwaysHidden)
        } label: {
          if actualBucket == .alwaysHidden {
            Label(L10n.tr("layout.ctx.hiddenCurrent"), systemImage: "checkmark")
          } else {
            Text(L10n.tr("layout.ctx.moveToHidden"))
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
