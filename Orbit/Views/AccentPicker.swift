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
        case .custom: "Własny kolor"
        }
    }
}

struct AccentPicker: View {
    static let orbitID = "com.local.orbit"
    static let appIDs = [orbitID] + SuiteApp.all.map(\.bundleID)
    var store = AccentStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Kolory aplikacji").font(.headline)
                Spacer()
                Button("Gotowe") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            Text("Wybierz kolor w dowolnym wierszu. Przycisk obok próbnika skopiuje go do wszystkich aplikacji.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            row("Orbit", id: Self.orbitID)
            ForEach(SuiteApp.all) { app in
                row(app.name, id: app.bundleID)
            }
            if failed {
                Text("Nie udało się zapisać koloru. Spróbuj ponownie.").foregroundStyle(Theme.Colors.error)
            }
        }
        .padding(18)
        .frame(width: 554)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func row(_ name: String, id: String) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: name).fontWeight(.medium)
            Spacer()
            ForEach(AppAccent.presets, id: \.self) { color in
                let selected = store.accent(for: id) == color
                Button {
                    apply(color, ids: [id])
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
            let active = store.accent(for: id)
            let saved = store.savedColor(for: id)
            if let saved {
                Button { apply(saved, ids: [id]) } label: {
                    Circle().fill(saved.base).frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(.secondary))
                        .overlay {
                            if active == saved {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(saved.ink)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help(Text(verbatim: saved.rawValue))
                .accessibilityLabel(Text(verbatim: name + " " + saved.rawValue))
                .accessibilityAddTraits(active == saved ? .isSelected : [])
            } else {
                Color.clear.frame(width: 22, height: 22)
            }
            ColorPicker("Własny kolor", selection: Binding(
                get: { (store.savedColor(for: id) ?? store.accent(for: id)).base },
                set: { if let rgb = AppAccent.rgb($0) { apply(.custom(rgb), ids: [id]) } }
            ), supportsOpacity: false)
            .labelsHidden()
            .accessibilityLabel(Text(verbatim: name + ", ") + Text("Własny kolor"))
            .help("Własny kolor")
            Button("Dla wszystkich") {
                apply(active, ids: Self.appIDs)
            }
            .controlSize(.small)
            .fixedSize()
            .disabled(Self.appIDs.allSatisfy { store.accent(for: $0) == active })
            .help("Zastosuj do wszystkich")
            .accessibilityLabel(Text(verbatim: name + ", ") + Text("Zastosuj do wszystkich"))
        }
    }

    private func apply(_ accent: AppAccent, ids: [String]) {
        do {
            try store.set(accent, for: ids)
            failed = false
        } catch { failed = true }
    }
}
