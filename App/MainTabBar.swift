import SwiftUI

/// Barra inferior igual à do Android (`BottomNav.jsx`): Início no centro, em destaque com o farol.
/// O Guia IA ocupa o lugar do Feed, que ainda não existe no iPhone.
struct MainTabBar: View {
    @Binding var selection: AppTab
    let isPremium: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                if tab == .home { centerItem } else { item(tab) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            Color.night
                .overlay(alignment: .top) { Color.surfaceLine.frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func item(_ tab: AppTab) -> some View {
        let isActive = selection == tab
        return Button { selection = tab } label: {
            VStack(spacing: 4) {
                AppIcon(tab.icon, size: 22)
                    .foregroundStyle(isActive ? Color.publicCyan : Color(hex: 0x94A3B8))
                    .overlay(alignment: .topTrailing) {
                        if tab == .premium && !isPremium {
                            AppIcon("lock", size: 11).foregroundStyle(Color(hex: 0xF59E0B)).offset(x: 9, y: -5)
                        }
                    }
                Text(tab.title.uppercased())
                    .font(.play(.caption2, bold: true))
                    .foregroundStyle(isActive ? Color.publicCyan : Color(hex: 0xCBD5E1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay(alignment: .top) {
                if isActive { Capsule().fill(Color.publicCyan).frame(width: 32, height: 2).offset(y: -6) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var centerItem: some View {
        Button { selection = .home } label: {
            VStack(spacing: 4) {
                AppIcon("farol", size: 52)
                    .foregroundStyle(Color.night)
                    .frame(width: 58, height: 58)
                    .background(LinearGradient(colors: [Color(hex: 0x2563EB), Color.publicCyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .padding(4)
                    .background(Color.night, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                    .shadow(color: Color.publicCyan.opacity(0.25), radius: 10, y: 4)
                Text(AppTab.home.title.uppercased())
                    .font(.play(.caption2, bold: true))
                    .foregroundStyle(Color.publicCyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .padding(.top, -28)
        .accessibilityLabel("Início")
        .accessibilityAddTraits(selection == .home ? .isSelected : [])
    }
}
