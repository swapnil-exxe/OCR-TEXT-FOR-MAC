import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case shortcuts = "Shortcuts"
    case automation = "Automation"
    case customWords = "Custom Words"
    case tesseract = "Tesseract"
    case ai = "AI & Privacy"
    case about = "About"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .shortcuts: return "command"
        case .automation: return "bolt.badge.automatic"
        case .customWords: return "text.badge.plus"
        case .tesseract: return "text.viewfinder"
        case .ai: return "lock.shield"
        case .about: return "info.circle"
        }
    }
}

private final class SettingsWindowViewModel: ObservableObject {
    @Published var selectedTab: SettingsTab = .general
}

struct SettingsWindowView: View {
    @StateObject private var viewModel = SettingsWindowViewModel()
    @Namespace private var tabNamespace

    var body: some View {
        GeometryReader { geo in
            let shapes: [GlassShapeDescriptor] = [
                GlassShapeDescriptor(x: 12, y: 10, width: max(100, geo.size.width - 24), height: 56, radius: 14),
                GlassShapeDescriptor(x: 16, y: 82, width: max(100, geo.size.width - 32), height: max(120, geo.size.height - 98), radius: 18)
            ]

            ZStack {
                RefractiveGlassBackground(shapes: shapes)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Top Liquid Glass tab bar with sliding Apple-style pill
                    HStack(spacing: 6) {
                        ForEach(SettingsTab.allCases) { tab in
                            let isSelected = viewModel.selectedTab == tab
                            Button {
                                withAnimation(SniperHATTheme.spring) {
                                    viewModel.selectedTab = tab
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.symbol)
                                        .font(.system(size: 16, weight: .medium))
                                    Text(tab.rawValue)
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .frame(width: 74, height: 50)
                                .foregroundStyle(isSelected ? SniperHATTheme.accent : .secondary)
                                .background {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.primary.opacity(0.10))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                                            )
                                            .matchedGeometryEffect(id: "activeSettingsTab", in: tabNamespace)
                                    } else {
                                        // Non-zero alpha fill + explicit contentShape ensures the entire tile is clickable
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.primary.opacity(0.001))
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityLabel(tab.rawValue)
                            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    Divider()
                        .opacity(0.35)

                    ScrollView {
                        Group {
                            switch viewModel.selectedTab {
                            case .general:
                                GeneralSettingsView()
                            case .shortcuts:
                                ShortcutsSettingsView()
                            case .automation:
                                AutomationSettingsView()
                            case .customWords:
                                CustomWordsSettingsView()
                            case .tesseract:
                                TesseractSettingsView()
                            case .ai:
                                AISettingsView()
                            case .about:
                                AboutSettingsView()
                            }
                        }
                        .id(viewModel.selectedTab)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 8)),
                            removal: .opacity
                        ))
                        .padding(20)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(width: 580, height: 500)
    }
}
