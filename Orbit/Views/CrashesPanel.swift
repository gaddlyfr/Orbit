import SwiftUI

/// Panel „Awarie”: padnięcia moich aplikacji z ostatnich 30 dni, zgrupowane po miejscu w kodzie.
struct CrashesPanel: View {
    @Environment(SuiteModel.self) private var model

    var body: some View {
        let crashes = model.crashes
        let groups = crashes.groups
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if groups.isEmpty {
                    Text("Żadna z aplikacji nie zamknęła się nieoczekiwanie w ostatnich 30 dniach.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Ostatnie 30 dni").font(.headline).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                if crashes.unseenCount > 0 {
                    Button("Oznacz wszystkie jako przejrzane") { crashes.markAllSeen() }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
            ForEach(groups) { group in
                Hairline()
                CrashGroupRow(group: group)
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.vertical, Theme.Spacing.m)
            }
        }
    }
}

/// Jedna grupa awarii: aplikacja, wersja, przyczyna, miejsce w kodzie i akcje.
struct CrashGroupRow: View {
    @Environment(SuiteModel.self) private var model
    let group: CrashGroup

    var body: some View {
        let report = group.latest
        let crashes = model.crashes
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: group.isUnseen ? "exclamationmark.triangle.fill" : "checkmark.circle")
                .foregroundStyle(group.isUnseen ? Theme.Colors.warning : Theme.Colors.textSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(verbatim: "\(report.appName) \(report.appVersion)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                    if group.count > 1 {
                        Text(verbatim: "\(group.count)×").font(.caption).foregroundStyle(.secondary)
                    }
                    if group.isUnseen {
                        Text("Nowa").font(.caption).foregroundStyle(Theme.Colors.warning)
                    }
                }
                Text(verbatim: report.messages.first ?? report.reason)
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
                if let frame = report.topOwnFrame {
                    Text(verbatim: frame)
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.Colors.textSecondary.opacity(0.8))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(report.date.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer(minLength: Theme.Spacing.s)
            HStack(spacing: 4) {
                Button {
                    Task { await crashes.copyDiagnostics(group) }
                } label: {
                    Label(crashes.copiedReportID == report.id ? "Skopiowano" : "Kopiuj diagnostykę",
                          systemImage: crashes.copiedReportID == report.id ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered).controlSize(.small)
                Menu {
                    Button("Zgłoś na GitHubie") { Task { await crashes.reportIssue(group) } }
                    Button("Otwórz w Konsoli") { crashes.openInConsole(report) }
                    Button("Pokaż raport w Finderze") { crashes.reveal(report) }
                    if group.isUnseen {
                        Divider()
                        Button("Oznacz jako przejrzane") { crashes.markSeen(group) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(Text("Więcej"))
                .accessibilityLabel(Text("Więcej"))
            }
        }
    }
}

/// Ostrzeżenie w okienku z paska menu: są nowe awarie.
struct CrashAlertRow: View {
    @Environment(SuiteModel.self) private var model
    var openWindow: () -> Void

    var body: some View {
        let crashes = model.crashes
        let unseen = crashes.groups.filter(\.isUnseen)
        if let group = unseen.first {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(Theme.Colors.warning)
                VStack(alignment: .leading, spacing: 1) {
                    Text(unseen.count > 1 ? "Nowe awarie: \(unseen.count)" : "Awaria: \(group.latest.appName)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text(verbatim: group.latest.messages.first ?? group.latest.reason)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if unseen.count == 1 {
                    Button {
                        Task { await crashes.copyDiagnostics(group) }
                    } label: {
                        Image(systemName: crashes.copiedReportID == group.latest.id ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.circleIcon)
                    .help(Text("Kopiuj diagnostykę"))
                    .accessibilityLabel(Text("Kopiuj diagnostykę"))
                }
                Button("Pokaż", action: openWindow).buttonStyle(.bordered).controlSize(.small)
            }
            .padding(.vertical, 6)
        }
    }
}
