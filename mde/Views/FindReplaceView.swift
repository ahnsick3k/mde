import SwiftUI
import AppKit

struct FindReplaceView: View {
    @EnvironmentObject var appState: AppState
    @FocusState private var focusedField: Field?

    private enum Field {
        case find
        case replace
    }

    private var hasMatches: Bool {
        appState.findMatchCount > 0 && !appState.findQuery.isEmpty
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)

                TextField("Find", text: $appState.findQuery)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .find)
                    .onSubmit {
                        appState.requestFindAction(.findNext)
                    }

                Text(matchLabel)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(minWidth: 72, alignment: .trailing)

                Button {
                    appState.requestFindAction(.findPrevious)
                } label: {
                    Image(systemName: "chevron.up")
                }
                .disabled(!hasMatches)

                Button {
                    appState.requestFindAction(.findNext)
                } label: {
                    Image(systemName: "chevron.down")
                }
                .disabled(!hasMatches)

                Button {
                    appState.isFindCaseSensitive.toggle()
                } label: {
                    Text("Aa")
                        .font(.system(size: 12, weight: appState.isFindCaseSensitive ? .semibold : .regular))
                        .frame(minWidth: 26)
                }
                .buttonStyle(.bordered)
                .tint(appState.isFindCaseSensitive ? .accentColor : nil)

                Button {
                    toggleReplaceRow()
                } label: {
                    Image(systemName: appState.isReplaceBarVisible ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                }
                .help(appState.isReplaceBarVisible ? "Hide Replace" : "Show Replace")

                Button {
                    appState.dismissFindReplace()
                } label: {
                    Image(systemName: "xmark")
                }
            }

            if appState.isReplaceBarVisible {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundColor(.secondary)

                    TextField("Replace", text: $appState.replaceQuery)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .replace)
                        .onSubmit {
                            appState.requestFindAction(.replaceCurrent)
                        }

                    Button("Replace") {
                        appState.requestFindAction(.replaceCurrent)
                    }
                    .disabled(!hasMatches)

                    Button("Replace All") {
                        appState.requestFindAction(.replaceAll)
                    }
                    .disabled(!hasMatches)
                }
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .padding(.top, 12)
        .padding(.horizontal, 12)
        .background(
            FindReplaceEscapeMonitor(isEnabled: appState.isFindBarVisible) {
                appState.dismissFindReplace()
            }
        )
        .onAppear {
            focusFindField()
        }
        .onChange(of: appState.isFindBarVisible) { isVisible in
            if isVisible {
                focusFindField()
            }
        }
        .onChange(of: appState.isReplaceBarVisible) { isVisible in
            if !isVisible, focusedField == .replace {
                focusFindField()
            }
        }
    }

    private var matchLabel: String {
        guard !appState.findQuery.isEmpty else { return "0 of 0" }
        guard appState.findMatchCount > 0 else { return "0 of 0" }
        return "\(appState.currentFindMatchIndex) of \(appState.findMatchCount)"
    }

    private func toggleReplaceRow() {
        appState.isReplaceBarVisible.toggle()
        if appState.isReplaceBarVisible {
            DispatchQueue.main.async {
                focusedField = .replace
            }
        } else {
            focusFindField()
        }
    }

    private func focusFindField() {
        DispatchQueue.main.async {
            focusedField = .find
        }
    }
}

private struct FindReplaceEscapeMonitor: NSViewRepresentable {
    let isEnabled: Bool
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onEscape: onEscape)
    }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.update(isEnabled: isEnabled, onEscape: onEscape)
        return NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(isEnabled: isEnabled, onEscape: onEscape)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.invalidate()
    }

    final class Coordinator {
        private var monitor: Any?
        private var isEnabled = false
        private var onEscape: () -> Void

        init(onEscape: @escaping () -> Void) {
            self.onEscape = onEscape
        }

        func update(isEnabled: Bool, onEscape: @escaping () -> Void) {
            self.onEscape = onEscape

            guard self.isEnabled != isEnabled else { return }
            self.isEnabled = isEnabled

            if isEnabled {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    guard let self, self.isEnabled else { return event }
                    if event.keyCode == 53 {
                        self.onEscape()
                        return nil
                    }
                    return event
                }
            } else {
                invalidate()
            }
        }

        func invalidate() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            invalidate()
        }
    }
}
