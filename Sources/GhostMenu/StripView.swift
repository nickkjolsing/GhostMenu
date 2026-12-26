import AppKit
import SwiftUI

/// What the strip shows, separate from how it was found so previews can supply samples.
struct StripItem: Identifiable {
    var id: String
    var name: String
    var icon: NSImage
}

/// The second row: a slim strip of hidden apps under the menu bar, ending in a gear.
struct StripView: View {
    enum Content {
        case items([StripItem])
        case needsAccess
    }

    var content: Content
    var selection: String?
    /// The selected app is open below, where its name would be in the way.
    var isOpen = false
    var onHover: (String?) -> Void = { _ in }
    var onOpen: (String) -> Void = { _ in }
    var onAllowAccess: () -> Void = {}

    var body: some View {
        strip
            .fixedSize()
            // An overlay, so the strip never shifts when a name appears.
            .overlay(alignment: .bottomLeading) { name }
            .padding(EdgeInsets(top: 0, leading: Self.sideMargin, bottom: isOpen ? 4 : 48, trailing: Self.sideMargin))
    }

    /// Transparent room beside the strip for its shadow and for long names.
    static let sideMargin: CGFloat = 90
    static let height: CGFloat = 38
    private static let buttonWidth: CGFloat = 38
    private static let spacing: CGFloat = 2
    private static let inset: CGFloat = 4

    /// An icon's left edge, measured from the strip's own left edge.
    static func buttonMinX(_ index: Int) -> CGFloat { inset + CGFloat(index) * (buttonWidth + spacing) }
    static func buttonMidX(_ index: Int) -> CGFloat { buttonMinX(index) + buttonWidth / 2 }

    /// The gear's left edge, measured back from the strip's right edge.
    static let menuButtonInset = inset + menuButtonWidth
    /// Stands in for the gear wherever an app's id would go.
    static let menuID = "menu"
    private static let menuButtonWidth: CGFloat = 32

    @ViewBuilder private var name: some View {
        if !isOpen, case .items(let items) = content, let index = items.firstIndex(where: { $0.id == selection }) {
            Text(items[index].name)
                .font(.system(size: 12))
                .lineLimit(1)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .modifier(Glass(radius: 6))
                .frame(maxWidth: 200)
                .fixedSize()
                .frame(width: 0) // Centers the name on the offset, whatever its length.
                .offset(x: Self.buttonMidX(index), y: 28)
                .accessibilityHidden(true)
        }
    }

    private var strip: some View {
        HStack(spacing: Self.spacing) {
            switch content {
            case .needsAccess:
                Text("Allow Accessibility to see hidden apps").font(.system(size: 13)).padding(.leading, 8)
                Button("Allow…", action: onAllowAccess).controlSize(.regular).padding(.leading, 8).padding(.trailing, 4)
            case .items(let items) where items.isEmpty:
                Image(nsImage: Artwork.sleepingIcon(height: 24)).padding(.leading, 8).accessibilityHidden(true)
                Text("Nothing is hidden").font(.system(size: 13)).padding(.leading, 4).padding(.trailing, 10)
            case .items(let items):
                ForEach(items) { item in
                    button(item.id, label: item.name, width: Self.buttonWidth) {
                        Image(nsImage: item.icon).resizable().interpolation(.high).frame(width: 22, height: 22)
                    }
                }
            }
            Rectangle().fill(.primary.opacity(0.14)).frame(width: 1, height: 18).padding(.horizontal, 3)
            button(Self.menuID, label: "Settings and more", width: Self.menuButtonWidth) {
                Image(systemName: "gearshape").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .padding(Self.inset)
        .modifier(Glass(radius: 13))
    }

    private func button(_ id: String, label: String, width: CGFloat, @ViewBuilder icon: () -> some View) -> some View {
        Button { onOpen(id) } label: {
            icon()
                .frame(width: width, height: Self.height - Self.inset * 2)
                .background(.primary.opacity(id == selection ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .onHover { onHover($0 ? id : nil) }
    }
}

private struct Glass: ViewModifier {
    var radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Backdrop(radius: radius))
            .overlay(shape.strokeBorder(.primary.opacity(0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
    }
}

/// Blurs what's behind the window, which SwiftUI materials can't do in a clear panel.
private struct Backdrop: NSViewRepresentable {
    var radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        let edge = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
