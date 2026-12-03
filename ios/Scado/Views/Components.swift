import SwiftUI

/// Pastiglia selezionabile, come i FilterChip di Android.
struct Chip: View {
    let title: String
    var selected: Bool = false
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if selected {
                    Image(systemName: "checkmark").font(.caption.bold())
                } else if let systemImage {
                    Image(systemName: systemImage).font(.caption.bold())
                }
                Text(title).font(.subheadline)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Palette.secondaryContainer : Color.clear, in: Capsule())
            .overlay(Capsule().stroke(selected ? Color.clear : Palette.outlineVariant))
            .foregroundStyle(Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ToastData: Identifiable {
    let id = UUID()
    let message: String
    var undo: (() -> Void)? = nil
}

/// Messaggio temporaneo in basso, con eventuale "Annulla".
struct ToastView: View {
    @Binding var toast: ToastData?

    var body: some View {
        ZStack {
            if let t = toast {
                HStack(spacing: 12) {
                    Text(t.message)
                        .font(.subheadline)
                        .foregroundStyle(Palette.toastText)
                        .lineLimit(2)
                    if let undo = t.undo {
                        Spacer(minLength: 4)
                        Button("Annulla") {
                            undo()
                            toast = nil
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(Palette.toastAction)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Palette.toastBackground, in: RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .padding(.horizontal, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: toast?.id)
        .task(id: toast?.id) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            toast = nil
        }
    }
}

/// Riquadro arrotondato per i campi dei moduli.
struct FieldBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    func fieldStyle() -> some View { modifier(FieldBackground()) }
}

extension Bundle {
    var versionString: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
