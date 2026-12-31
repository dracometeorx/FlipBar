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
              Text(L10n.tr("status.menu.showAll"))
                .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
          } else {
            Button {
              store.setEnabled(true)
            } label: {
              Text(L10n.tr("status.menu.enable"))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(!store.canEnable)
          }
        }
        Button(L10n.tr("menu.quit")) {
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
    if !store.trusted { return L10n.tr("sidebar.status.needsAX") }
    if store.swapped { return store.activePageName }
    if store.active { return L10n.tr("sidebar.status.active", store.hiddenCount) }
    if store.enabled { return L10n.tr("sidebar.status.waiting") }
    return L10n.tr("sidebar.status.paused")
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
          Label(L10n.tr("header.rescan"), systemImage: "arrow.clockwise")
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
            Button(L10n.tr("general.grantAX")) {
              store.openPermissionGuide(.accessibility)
            }
            .buttonStyle(.borderedProminent)
          } else if store.enabled {
            Button(L10n.tr("status.menu.showAll")) {
              store.setEnabled(false)
            }
          } else {
            Button(L10n.tr("status.menu.enable")) {
              store.setEnabled(true)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!store.canEnable)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("general.behavior.title"))
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("settings.language"))
                Text(L10n.tr("settings.language.hint"))
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer()
              Picker(
                "",
                selection: Binding(get: { store.language }, set: store.setLanguage)
              ) {
                ForEach(AppLanguage.allCases, id: \.self) { lang in
                  Text(lang.title).tag(lang)
                }
              }
              .labelsHidden()
              .frame(width: 170)
            }
            Divider()
            Toggle(
              L10n.tr("general.launchAtLogin"),
              isOn: Binding(get: { store.launchAtLogin }, set: store.setLaunchAtLogin)
            )
            if store.loginItemStatus == .requiresApproval || !store.installed {
              HStack(spacing: 7) {
                Circle()
                  .fill(Color.orange)
                  .frame(width: 6, height: 6)
                Text(
                  !store.installed
                    ? L10n.tr("general.launchAtLogin.installHint")
                    : L10n.tr("general.launchAtLogin.approvalHint")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                if store.loginItemStatus == .requiresApproval {
                  Button(L10n.tr("general.launchAtLogin.openSettings")) {
                    store.openLoginItemsSettings()
                  }
                  .controlSize(.mini)
                }
              }
            }
            Divider()
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("general.newAppPolicy"))
                Text(L10n.tr("general.newAppPolicy.hint"))
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer()
              Picker(
                "",
                selection: Binding(get: { store.newAppPolicy }, set: store.setNewAppPolicy)
              ) {
                ForEach(NewAppPolicy.allCases, id: \.self) { policy in
                  Text(policy.title).tag(policy)
                }
              }
              .labelsHidden()
              .frame(width: 170)
            }
            Divider()
            Toggle(
              L10n.tr("general.scroll"),
              isOn: Binding(get: { store.scroll }, set: store.setScroll)
            )
            if store.scroll {
              Toggle(
                L10n.tr("general.invertScroll"),
                isOn: Binding(get: { store.invertScroll }, set: store.setInvertScroll)
              )
            }
            Divider()
            HStack {
              Text(L10n.tr("general.autoReturn"))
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
              L10n.tr("general.animate"),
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
                    ? L10n.tr("general.screenCapture.granted")
                    : L10n.tr("general.screenCapture.needed")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                if !store.screenCaptureGranted {
                  Button(L10n.tr("general.screenCapture.grant")) {
                    store.openPermissionGuide(.screenRecording)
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
    if !store.trusted { return L10n.tr("general.status.needsAX.title") }
    if store.swapped { return L10n.tr("general.status.swapped.title", store.activePageName) }
    if store.active { return L10n.tr("general.status.active.title", store.hiddenCount) }
    if store.enabled { return L10n.tr("general.status.waiting.title") }
    return L10n.tr("general.status.paused.title")
  }

  private var statusSummarySubtitle: String {
    if !store.trusted { return L10n.tr("general.status.needsAX.subtitle") }
    if !store.layout.hasConfiguredHiddenApps { return L10n.tr("general.status.empty.subtitle") }
    if store.active { return L10n.tr("general.status.active.subtitle") }
    return L10n.tr("general.status.paused.subtitle", store.layout.configuredHiddenCount)
  }

  // MARK: - Appearance

  private var appearanceSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("appearance.menuBarIcon.title"))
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
              L10n.tr("appearance.showCountBadge"),
              isOn: Binding(get: { store.appearance.showCountBadge }, set: store.setShowCountBadge)
            )
            .toggleStyle(.switch)
            Divider()
            ownIconSettings
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        HStack {
          sectionTitle(L10n.tr("appearance.hud.title"))
          Spacer()
          Button(L10n.tr("appearance.hud.preview")) {
            store.previewHUD()
          }
          .controlSize(.small)
        }
        settingsCard {
          VStack(alignment: .leading, spacing: 14) {
            hudLivePreview

            LazyVGrid(
              columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5),
              spacing: 8
            ) {
              ForEach(HUDTheme.allCases, id: \.self) { theme in
                let isSelected = store.appearance.hudTheme == theme
                Button {
                  store.setHUDTheme(theme)
                } label: {
                  VStack(spacing: 6) {
                    hudThemeSwatch(theme)
                    Text(theme.title)
                      .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                  }
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 8)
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

            HStack {
              Text(L10n.tr("appearance.hud.indicator"))
              Spacer()
              Picker(
                "",
                selection: Binding(
                  get: { store.appearance.hudIndicatorStyle },
                  set: store.setHUDIndicatorStyle
                )
              ) {
                ForEach(HUDIndicatorStyle.allCases, id: \.self) { style in
                  Text(style.title).tag(style)
                }
              }
              .pickerStyle(.segmented)
              .labelsHidden()
              .frame(width: 280)
            }

            Divider()

            HStack(spacing: 12) {
              Text(L10n.tr("appearance.hud.tintColor"))
              Spacer()
              ForEach(HUDTintColor.allCases, id: \.self) { color in
                let selected = store.appearance.hudTintColor == color
                Button {
                  store.setHUDTintColor(color)
                } label: {
                  Circle()
                    .fill(swatchSwiftUIColor(color))
                    .frame(width: 18, height: 18)
                    .overlay(
                      Circle()
                        .strokeBorder(
                          selected ? Color.primary : Color.primary.opacity(0.16),
                          lineWidth: selected ? 2 : 0.75
                        )
                        .padding(-2.5)
                    )
                }
                .buttonStyle(.plain)
                .help(color.title)
              }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(L10n.tr("appearance.hud.tintIntensity"))
                Spacer()
                Text("\(Int((store.appearance.hudTintIntensity * 100).rounded()))%")
                  .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                  .foregroundStyle(.secondary)
              }
              Slider(
                value: Binding(
                  get: { store.appearance.hudTintIntensity },
                  set: store.setHUDTintIntensity
                ),
                in: 0...1
              )
              if HUDStyleMath.needsReadabilityWarning(
                theme: store.appearance.hudTheme,
                tint: store.appearance.hudTintIntensity
              ) {
                HStack(spacing: 6) {
                  Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                  Text(L10n.tr("appearance.hud.readabilityWarning"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
              }
            }
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        HStack {
          sectionTitle(L10n.tr("appearance.display.title"))
          Spacer()
          Button(
            store.isRepositioningHUD
              ? L10n.tr("appearance.display.finishAdjust")
              : L10n.tr("appearance.display.startAdjust")
          ) {
            store.setRepositioningHUD(!store.isRepositioningHUD)
          }
          .controlSize(.small)
          .buttonStyle(.borderedProminent)
          if !store.hudPlacements.isEmpty {
            Button(L10n.tr("appearance.display.resetAll")) {
              store.resetAllHUDPlacements()
            }
            .controlSize(.small)
          }
        }
        settingsCard {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { idx, screen in
              let key = DisplayIdentity.key(for: screen)
              let placement = store.hudPlacements[key]
              if idx > 0 { Divider() }
              HStack(spacing: 10) {
                Image(systemName: "display")
                  .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                  Text(DisplayIdentity.summaryName(for: screen))
                    .font(.callout.weight(.medium))
                  Text("\(Int(screen.frame.width))×\(Int(screen.frame.height))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Text(placement?.dockEdge.title ?? L10n.tr("hud.dock.default"))
                  .font(.caption)
                  .foregroundStyle(placement == nil ? Color.secondary : Color.accentColor)
                if placement != nil {
                  Button(L10n.tr("appearance.display.reset")) {
                    store.resetHUDPlacement(for: key)
                  }
                  .controlSize(.mini)
                }
              }
            }
            Text(L10n.tr("appearance.display.hint"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("appearance.feedback.title"))
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            Toggle(
              L10n.tr("appearance.feedback.haptics"),
              isOn: Binding(
                get: { store.appearance.hapticFeedback },
                set: store.setHapticFeedback
              )
            )
            Divider()
            Toggle(
              L10n.tr("appearance.feedback.dockGlow"),
              isOn: Binding(
                get: { store.appearance.dockGlowEnabled },
                set: store.setDockGlowEnabled
              )
            )
            if store.appearance.dockGlowEnabled {
              HStack(spacing: 12) {
                Text(L10n.tr("appearance.feedback.glowColor"))
                Spacer()
                ForEach(HUDTintColor.allCases, id: \.self) { color in
                  let selected = store.appearance.dockGlowColor == color
                  Button {
                    store.setDockGlowColor(color)
                  } label: {
                    Circle()
                      .fill(swatchSwiftUIColor(color))
                      .frame(width: 18, height: 18)
                      .overlay(
                        Circle()
                          .strokeBorder(
                            selected ? Color.primary : Color.primary.opacity(0.16),
                            lineWidth: selected ? 2 : 0.75
                          )
                          .padding(-2.5)
                      )
                  }
                  .buttonStyle(.plain)
                  .help(color.title)
                }
              }
            }
          }
          .toggleStyle(.switch)
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("appearance.battery.title"))
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            Toggle(
              L10n.tr("appearance.battery.show"),
              isOn: Binding(
                get: { store.appearance.showBatteryWidget },
                set: store.setShowBatteryWidget
              )
            )
            if store.appearance.showBatteryWidget {
              Divider()
              Toggle(
                L10n.tr("appearance.battery.colorStatus"),
                isOn: Binding(
                  get: { store.appearance.batteryColorStatus },
                  set: store.setBatteryColorStatus
                )
              )
            }
            Text(L10n.tr("appearance.battery.hint"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
          .toggleStyle(.switch)
        }
      }
    }
  }

  private func swatchSwiftUIColor(_ tint: HUDTintColor) -> Color {
    guard let rgb = tint.rgb else { return Color.accentColor }
    return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
  }

  private func hudThemeSwatch(_ theme: HUDTheme) -> some View {
    let baseColor = swatchSwiftUIColor(store.appearance.hudTintColor)
    let height: CGFloat = 18
    return ZStack {
      switch theme {
      case .system:
        Capsule()
          .fill(Color(nsColor: .windowBackgroundColor).opacity(0.68))
        Capsule()
          .fill(
            LinearGradient(
              colors: [Color.white.opacity(0.45), .clear],
              startPoint: .top,
              endPoint: .bottom
            )
          )
        Capsule()
          .strokeBorder(Color.white.opacity(0.55), lineWidth: 0.85)
        HStack(spacing: 3) {
          Capsule().fill(baseColor).frame(width: 9, height: 3.5)
          Circle().fill(Color.secondary.opacity(0.48)).frame(width: 3.5, height: 3.5)
        }

      case .liquidGlass:
        Capsule()
          .fill(
            LinearGradient(
              colors: [
                Color(red: 0.28, green: 0.54, blue: 0.86).opacity(0.16),
                Color.white.opacity(0.08),
                Color(red: 0.90, green: 0.58, blue: 0.48).opacity(0.14),
              ],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
        Capsule()
          .strokeBorder(
            LinearGradient(
              colors: [Color.white.opacity(0.95), Color.white.opacity(0.28), Color.white.opacity(0.85)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 1.05
          )
        HStack(spacing: 3) {
          Capsule().fill(baseColor).frame(width: 9, height: 3.5)
          Circle().fill(Color.white.opacity(0.68)).frame(width: 3.5, height: 3.5)
        }
        .shadow(color: .black.opacity(0.28), radius: 1.2, y: 0.5)

      case .frost:
        Capsule()
          .fill(Color(red: 0.96, green: 0.985, blue: 1.0).opacity(0.68))
        Capsule()
          .strokeBorder(Color.white.opacity(0.92), lineWidth: 1.1)
        HStack(spacing: 3) {
          Capsule().fill(baseColor).frame(width: 9, height: 3.5)
          Circle().fill(Color(white: 0.25).opacity(0.32)).frame(width: 3.5, height: 3.5)
        }

      case .graphite:
        Capsule()
          .fill(
            LinearGradient(
              colors: [
                Color(red: 0.14, green: 0.15, blue: 0.18).opacity(0.68),
                Color(red: 0.05, green: 0.06, blue: 0.08).opacity(0.68),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          )
        Capsule()
          .strokeBorder(Color.white.opacity(0.34), lineWidth: 0.9)
        HStack(spacing: 3) {
          Capsule().fill(Color.white).frame(width: 9, height: 3.5)
          Circle().fill(Color.white.opacity(0.42)).frame(width: 3.5, height: 3.5)
        }

      case .tinted:
        Capsule()
          .fill(
            LinearGradient(
              colors: [baseColor, baseColor.opacity(0.76)],
              startPoint: .top,
              endPoint: .bottom
            )
          )
        Capsule()
          .fill(
            LinearGradient(
              colors: [Color.white.opacity(0.32), .clear],
              startPoint: .top,
              endPoint: .center
            )
          )
        Capsule()
          .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.9)
        HStack(spacing: 3) {
          Capsule().fill(Color.white).frame(width: 9, height: 3.5)
          Circle().fill(Color.white.opacity(0.55)).frame(width: 3.5, height: 3.5)
        }
      }
    }
    .frame(width: 44, height: height)
    .shadow(color: .black.opacity(theme == .frost ? 0.12 : 0.18), radius: 2, y: 1)
  }

  private var hudLivePreview: some View {
    let pos = store.navigablePagePosition()
    let pageName = store.activePageName
    let width = HUDCapsuleSurfaceView.measureWidth(
      pageName: pageName,
      pageIndex: pos.index,
      pageCount: pos.count,
      style: store.appearance.hudIndicatorStyle
    )

    return ZStack {
      // High-contrast vibrant wallpaper-like backdrop so Liquid Glass refraction,
      // icy white frost, obsidian graphite, and vivid ink tint are immediately unmistakable.
      ZStack {
        LinearGradient(
          colors: [
            Color(red: 0.08, green: 0.24, blue: 0.62),
            Color(red: 0.10, green: 0.56, blue: 0.72),
            Color(red: 0.94, green: 0.44, blue: 0.34),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        HStack(spacing: 14) {
          ForEach(0..<10, id: \.self) { idx in
            RoundedRectangle(cornerRadius: 4, style: .continuous)
              .fill(
                idx.isMultiple(of: 2)
                  ? Color.white.opacity(0.20)
                  : Color.black.opacity(0.18)
              )
              .frame(width: 14, height: 96)
              .rotationEffect(.degrees(22))
          }
        }
        Circle()
          .fill(
            RadialGradient(
              colors: [Color(red: 1.0, green: 0.84, blue: 0.32).opacity(0.85), .clear],
              center: .center,
              startRadius: 2,
              endRadius: 56
            )
          )
          .frame(width: 112, height: 112)
          .offset(x: -78, y: -12)
        Circle()
          .fill(
            RadialGradient(
              colors: [Color(red: 0.96, green: 0.28, blue: 0.62).opacity(0.75), .clear],
              center: .center,
              startRadius: 2,
              endRadius: 52
            )
          )
          .frame(width: 104, height: 104)
          .offset(x: 68, y: 14)
      }
      .frame(height: 68)
      .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

      HUDLivePreviewRepresentable(
        appearance: store.appearance,
        pageIndex: pos.index,
        pageCount: pos.count,
        pageName: pageName
      )
      .frame(width: width, height: HUDCapsuleSurfaceView.defaultHeight)
      .shadow(
        color: .black.opacity(store.appearance.hudTheme == .liquidGlass ? 0.0 : 0.24),
        radius: 8,
        y: 3
      )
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
      Picker(L10n.tr("appearance.ownIcon.label"), selection: placement) {
        Text(L10n.tr("appearance.ownIcon.alwaysVisible")).tag(OwnIconPlacement.alwaysVisible)
        Text(L10n.tr("appearance.ownIcon.page")).tag(pageMode)
        Text(L10n.tr("appearance.ownIcon.alwaysHidden")).tag(OwnIconPlacement.alwaysHidden)
      }
      .pickerStyle(.segmented)
      if case .page = placement.wrappedValue {
        Picker(L10n.tr("appearance.ownIcon.pagePicker"), selection: placement) {
          ForEach(pages) { page in
            Text(page.localizedDisplayName).tag(OwnIconPlacement.page(page.id))
          }
        }
      }
      Text(L10n.tr("appearance.ownIcon.hint"))
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Permissions & Diagnostics

  private var permissionsSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          sectionTitle(L10n.tr("perm.checklist.title"))
          Spacer()
          Button {
            store.openPermissionGuide(store.nextUngrantedPermissionKind)
          } label: {
            Label(L10n.tr("permGuide.launchButton"), systemImage: "hand.draw")
          }
          .controlSize(.small)
        }
        settingsCard {
          VStack(spacing: 12) {
            diagnosticRow(
              title: L10n.tr("perm.install"),
              ok: store.installed,
              status: store.installed ? L10n.tr("perm.install.ok") : L10n.tr("perm.install.warn"),
              actionTitle: nil,
              action: nil
            )
            Divider()
            diagnosticRow(
              title: L10n.tr("perm.ax"),
              ok: store.trusted,
              status: store.trusted ? L10n.tr("perm.ax.ok") : L10n.tr("perm.ax.warn"),
              actionTitle: store.trusted ? L10n.tr("perm.ax.recheck") : L10n.tr("perm.openSettings"),
              action: {
                if store.trusted {
                  store.refresh()
                } else {
                  store.openPermissionGuide(.accessibility)
                }
              }
            )
            Divider()
            diagnosticRow(
              title: L10n.tr("perm.sc"),
              ok: store.screenCaptureGranted,
              status: store.screenCaptureGranted ? L10n.tr("perm.sc.ok") : L10n.tr("perm.sc.warn"),
              actionTitle: store.screenCaptureGranted ? nil : L10n.tr("perm.openSettings"),
              action: store.screenCaptureGranted
                ? nil : { store.openPermissionGuide(.screenRecording) }
            )
            Divider()
            diagnosticRow(
              title: L10n.tr("perm.conflict"),
              ok: store.conflict == nil,
              status: store.conflict.map { L10n.tr("perm.conflict.found", $0) } ?? L10n.tr("perm.conflict.none"),
              actionTitle: nil,
              action: nil
            )
            Divider()
            diagnosticRow(
              title: L10n.tr("perm.api"),
              ok: store.supported,
              status: store.supported ? L10n.tr("perm.api.ok") : L10n.tr("perm.api.warn"),
              actionTitle: nil,
              action: nil
            )
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("perm.compensation.title"))
        settingsCard {
          VStack(alignment: .leading, spacing: 12) {
            Toggle(
              L10n.tr("perm.focusProxy.toggle"),
              isOn: Binding(get: { store.appearance.showFocusProxy }, set: store.setShowFocusProxy)
            )
            .toggleStyle(.switch)
            Divider()
            diagnosticRow(
              title: L10n.tr("perm.fda"),
              ok: store.fullDiskAccessGranted,
              status: store.fullDiskAccessGranted
                ? L10n.tr("perm.fda.ok")
                : L10n.tr("perm.fda.warn"),
              actionTitle: store.fullDiskAccessGranted ? nil : L10n.tr("perm.openSettings"),
              action: store.fullDiskAccessGranted
                ? nil : { store.openPermissionGuide(.fullDiskAccess) }
            )
            Divider()
            HStack(spacing: 8) {
              Text(L10n.tr("perm.focus.current"))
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
                Text(L10n.tr("perm.focus.off"))
                  .font(.callout)
                  .foregroundStyle(Color.secondary)
              }
              Button(L10n.tr("perm.focus.checkNow")) {
                store.refreshFocus()
              }
              .controlSize(.small)
            }
            Text(L10n.tr("perm.focus.hint"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        sectionTitle(L10n.tr("perm.safety.title"))
        settingsCard {
          Text(L10n.tr("perm.safety.body"))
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

private struct HUDLivePreviewRepresentable: NSViewRepresentable {
  let appearance: AppearanceConfig
  let pageIndex: Int
  let pageCount: Int
  let pageName: String

  func makeNSView(context: Context) -> HUDCapsuleSurfaceView {
    let view = HUDCapsuleSurfaceView(
      frame: NSRect(x: 0, y: 0, width: 132, height: HUDCapsuleSurfaceView.defaultHeight),
      withinWindowBlending: true
    )
    view.applyStyle(
      appearance: appearance,
      pageIndex: pageIndex,
      pageCount: pageCount,
      pageName: pageName,
      forceRebuildDots: true
    )
    return view
  }

  func updateNSView(_ nsView: HUDCapsuleSurfaceView, context: Context) {
    nsView.applyStyle(
      appearance: appearance,
      pageIndex: pageIndex,
      pageCount: pageCount,
      pageName: pageName,
      forceRebuildDots: false
    )
  }
}
