import AppKit
import SwiftUI

private struct Tile: View {
  let item: Extra
  let label: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      VStack(spacing: 5) {
        AppImage(pid: item.pid, size: 33)
        Text(label).font(.system(size: 10.5, weight: .medium)).lineLimit(1).truncationMode(.tail)
      }
      .frame(width: 65, height: 68)
      .background(.primary.opacity(0.044), in: RoundedRectangle(cornerRadius: 13))
      .contentShape(Rectangle())
    }.buttonStyle(.plain)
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
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Image(systemName: "square.grid.2x2.fill").foregroundStyle(Color.accentColor)
        Text(store.editing ? "管理图标" : "FoldBar").font(.headline)
        if store.scanning { ProgressView().controlSize(.mini) }
        Spacer()
        if store.trusted {
          Button {
            store.refresh()
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .buttonStyle(.borderless).help("重新扫描菜单栏")
          Button(store.editing ? "完成" : "管理") { store.editing.toggle() }
            .controlSize(.small)
        }
      }.padding(.horizontal, 16).frame(height: 49)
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
        }.padding(12).background(.orange.opacity(0.12))
      }
      if !store.trusted {
        welcome
      } else if store.editing {
        manager
      } else if store.chosen.isEmpty {
        VStack(spacing: 12) {
          Image(systemName: "square.grid.2x2").font(.system(size: 29)).foregroundStyle(.secondary)
          Text(store.layout.order.isEmpty ? "把不常用的图标放进这里" : "收纳的应用尚未就绪").font(.headline)
          Button("选择应用") { store.editing = true }.buttonStyle(.borderedProminent)
        }.frame(maxWidth: .infinity).padding(.vertical, 28)
      } else {
        let selected = store.chosen
        ScrollView {
          LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(65), spacing: 6), count: 4), spacing: 4
          ) {
            ForEach(selected) { item in
              let group = selected.filter { $0.bundle == item.bundle }
              let rank = (group.firstIndex(of: item) ?? 0) + 1
              Tile(item: item, label: group.count == 1 ? item.name : "\(item.name) \(rank)") {
                store.press(item)
              }
            }
          }.padding(.vertical, 10)
        }.frame(height: CGFloat(min(4, (selected.count + 3) / 4)) * 72 + 18)
      }
      if store.trusted, let note = store.caution {
        Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true
        )
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
      }
      Divider()
      HStack {
        if store.trusted {
          if store.enabled {
            Button("全部显示") { store.setEnabled(false) }.controlSize(.small)
            Text(store.active ? "已收纳" : "等待中").font(.caption).foregroundStyle(.secondary)
          } else {
            Button("开启收纳") { store.setEnabled(true) }.controlSize(.small)
              .buttonStyle(.borderedProminent).disabled(!store.canEnable)
            Text("仅面板").font(.caption).foregroundStyle(.secondary)
          }
        } else {
          Button("重新检查权限") { store.refresh() }.buttonStyle(.link)
        }
        Spacer()
        Button("退出") { NSApp.terminate(nil) }.buttonStyle(.borderless)
      }.padding(.horizontal, 16).frame(height: 44)
    }
    .frame(width: 318)
  }

  private var welcome: some View {
    VStack(spacing: 12) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60, height: 60)
      Text("一个箭头，收好菜单栏").font(.system(size: 17, weight: .semibold))
      Text(
        store.installed
          ? "用辅助功能查找和点击菜单栏图标。\n不录屏，不联网，不读取菜单内容。" : "先将 FoldBar.app 放进「应用程序」，\n再打开它并允许辅助功能。"
      )
      .multilineTextAlignment(.center).foregroundStyle(.secondary).lineSpacing(3)
      if store.installed {
        Button("打开辅助功能设置") { MenuAccess.request() }.buttonStyle(.borderedProminent)
      }
    }.padding(.vertical, 24).frame(maxWidth: .infinity)
  }

  private var manager: some View {
    let list = store.entries
    let picked = store.layout.order
    let available = list.reduce(into: [String]()) { ids, e in
      if !ids.contains(e.bundle) && !picked.contains(e.bundle) { ids.append(e.bundle) }
    }
    return VStack(spacing: 10) {
      ScrollView {
        VStack(spacing: 3) {
          if !picked.isEmpty {
            section("面板内 · 按应用收纳")
            ForEach(picked, id: \.self) { row($0, selected: true) }
          }
          section("可添加的菜单栏应用")
          if available.isEmpty {
            Text(store.scanning ? "正在查找…" : "没有其他可添加的应用").font(.caption).foregroundStyle(.secondary)
              .padding(8)
          }
          ForEach(available, id: \.self) { row($0, selected: false) }
        }.padding(.horizontal, 12)
      }.frame(height: 202)
      Divider()
      VStack(alignment: .leading, spacing: 9) {
        Toggle("在菜单栏右侧滚动展开", isOn: Binding(get: { store.scroll }, set: store.setScroll))
        Toggle("闲置 15 秒后收起", isOn: Binding(get: { store.autoClose }, set: store.setClose))
        Text("收纳使用非公开接口。专注模式等系统图标可能消失，点「全部显示」或退出即可恢复。")
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.toggleStyle(.switch).controlSize(.small).padding(.horizontal, 16).padding(.bottom, 10)
    }
  }
  private func section(_ title: String) -> some View {
    Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).padding(.bottom, 3)
  }
  private func row(_ id: String, selected: Bool) -> some View {
    let entry = store.entries.first { $0.bundle == id }
    return HStack(spacing: 8) {
      AppImage(pid: entry?.pid ?? -1, size: 22)
      Text(entry?.name ?? id).lineLimit(1).truncationMode(.middle).help(id)
      if entry == nil { Text("离线").font(.caption).foregroundStyle(.secondary) }
      Spacer()
      if selected {
        Button {
          store.move(id, -1)
        } label: {
          Image(systemName: "chevron.up")
        }
        .disabled(store.layout.order.first == id).help("上移")
        Button {
          store.move(id, 1)
        } label: {
          Image(systemName: "chevron.down")
        }
        .disabled(store.layout.order.last == id).help("下移")
      }
      Button {
        store.toggle(id)
      } label: {
        Image(systemName: selected ? "minus.circle" : "plus.circle.fill")
          .font(.system(size: 16)).foregroundStyle(selected ? Color.secondary : Color.accentColor)
      }.help(selected ? "移出面板" : "添加到面板")
    }.buttonStyle(.borderless).frame(height: 30).padding(.horizontal, 4)
  }
}
