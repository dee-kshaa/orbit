import SwiftUI

struct RadialMenuView: View {
    let onDismiss: () -> Void
    @State private var context: OrbitContext
    @State private var result: String?
    @State private var runningAction: String?
    @State private var selectedIndex = 0
    @State private var appeared = false

    private var actions: [OrbitAction] { ActionRegistry.shared.available(for: context) }

    init(context: OrbitContext, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        _context = State(initialValue: context)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .overlay(Circle().strokeBorder(.white.opacity(0.24), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 30, y: 16)
            Circle().fill(RadialGradient(colors: [.white.opacity(0.11), .clear], center: .topLeading, startRadius: 0, endRadius: 280)).padding(1)

            VStack(spacing: 5) {
                Text("ORBIT").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(2.2).foregroundStyle(.secondary)
                Text(result ?? context.detail).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.center)
                    .lineLimit(3).frame(width: 160, height: 52)
                Text(context.kind == .unknown ? "No selection" : "\(context.source) · \(Int(context.confidence * 100))%")
                    .font(.system(size: 9, weight: .medium, design: .rounded)).foregroundStyle(.tertiary)
                Text("⌥ Space  ·  Esc to close").font(.system(size: 9, weight: .medium, design: .rounded)).foregroundStyle(.tertiary)
            }
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                actionButton(action, index: index)
            }
        }
        .frame(width: 340, height: 340)
        .scaleEffect(appeared ? 1 : 0.88)
        .opacity(appeared ? 1 : 0)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: appeared)
        .onAppear { appeared = true }
        .background(KeyboardCapture(onEscape: onDismiss, onMove: moveSelection, onActivate: activateSelection).frame(width: 0, height: 0))
    }

    private func actionButton(_ action: OrbitAction, index: Int) -> some View {
        let count = max(actions.count, 1)
        let angle = (Double(index) / Double(count)) * 2 * Double.pi - Double.pi / 2
        let radius = 126.0
        let highlighted = selectedIndex == index
        return Button {
            selectedIndex = index
            Task { await run(action) }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: action.symbol).font(.system(size: 18, weight: .medium))
                Text(action.name).font(.system(size: 9, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(highlighted ? Color.accentColor : Color.primary)
            .frame(width: 70, height: 62)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.white.opacity(highlighted ? 0.42 : 0.18), lineWidth: 1))
            .shadow(color: .black.opacity(highlighted ? 0.15 : 0.07), radius: highlighted ? 12 : 6, y: 4)
            .scaleEffect(highlighted ? 1.08 : 1)
        }
        .buttonStyle(.plain)
        .disabled(runningAction != nil)
        .position(x: 170 + cos(angle) * radius, y: 170 + sin(angle) * radius)
        .help(action.description)
        .onHover { if $0 { selectedIndex = index } }
    }

    @MainActor private func run(_ action: OrbitAction) async {
        runningAction = action.id
        result = "Working…"
        let choosingFile = action.id == "choose-file"
        if choosingFile { RadialMenuController.shared.suspendOutsideClickDismissal() }
        if choosingFile {
            if let url = await ImageActionExecutor.chooseFileURL() {
                context = ContextDetectionEngine().context(forFileURLs: [url], source: "file-picker", confidence: 0.99)
                result = await ImageActionExecutor.inspect(url)
            } else {
                result = "No file selected."
            }
        } else {
            result = await action.handler(context)
        }
        if choosingFile { RadialMenuController.shared.resumeOutsideClickDismissal() }
        runningAction = nil
    }

    private func moveSelection(_ delta: Int) {
        guard !actions.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + actions.count) % actions.count
    }

    private func activateSelection() {
        guard actions.indices.contains(selectedIndex) else { return }
        Task { await run(actions[selectedIndex]) }
    }
}

private struct KeyboardCapture: NSViewRepresentable {
    let onEscape: () -> Void
    let onMove: (Int) -> Void
    let onActivate: () -> Void
    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        view.onEscape = onEscape; view.onMove = onMove; view.onActivate = onActivate
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }
    func updateNSView(_ nsView: KeyView, context: Context) {
        nsView.onEscape = onEscape; nsView.onMove = onMove; nsView.onActivate = onActivate
    }
}

private final class KeyView: NSView {
    var onEscape: (() -> Void)?
    var onMove: ((Int) -> Void)?
    var onActivate: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: onEscape?()
        case 123, 126: onMove?(-1)
        case 124, 125: onMove?(1)
        case 36, 49: onActivate?()
        default: super.keyDown(with: event)
        }
    }
}
