import SwiftUI
import GaddlyUI

private extension AppAccent {
    var title: LocalizedStringKey {
        switch self {
        case .violet: "Domyślny"
        case .white: "Biały"
        case .blue: "Niebieski"
        case .mint: "Miętowy"
        case .amber: "Bursztynowy"
        case .coral: "Koralowy"
        case .pink: "Różowy"
        }
    }
}

struct AccentPicker: View {
    var store = AccentStore.shared
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kolory aplikacji").font(.headline)
            Text("Wybierz akcent dla każdej aplikacji. Pierwszy kolor przywraca jej domyślny wygląd.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            row("Orbit", id: "com.local.orbit")
            ForEach(SuiteApp.all) { app in
                row(app.name, id: app.bundleID)
            }
            if failed {
                Text("Nie udało się zapisać koloru. Spróbuj ponownie.").foregroundStyle(Theme.Colors.error)
            }
        }
        .padding(18)
        .frame(width: 380)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func row(_ name: String, id: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: name).fontWeight(.medium)
            Spacer()
            ForEach(AppAccent.allCases, id: \.self) { color in
                let selected = store.accent(for: id) == color
                Button {
                    do {
                        try store.set(color, for: id)
                        failed = false
                    } catch { failed = true }
                } label: {
                    Circle().fill(color.base)
                        .frame(width: 22, height: 22)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(color.ink)
                            }
                        }
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Text(color.title))
                .accessibilityLabel(Text(verbatim: name + ", ") + Text(color.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
