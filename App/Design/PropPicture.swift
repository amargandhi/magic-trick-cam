//  PropPicture.swift
//  The picture of an item wherever it is chosen or listed: a rendered thumbnail of the real 3D model for
//  the six bundled USDZ props, a swatch in its own colours for a background, and the SF Symbol for the
//  props built in code (and while a thumbnail loads, or if it cannot be made).

import SwiftUI
import QuickLookThumbnailing

/// Thumbnails of the bundled models, made once by Quick Look and kept in memory.
@MainActor
@Observable
final class PropThumbnails {
    static let shared = PropThumbnails()

    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var requested: Set<String> = []

    /// Renders the thumbnail for a bundled model once; later calls return at once.
    func load(_ file: String, scale: CGFloat) async {
        guard images[file] == nil, !requested.contains(file),
              let url = Bundle.main.url(forResource: file, withExtension: "usdz") else { return }
        requested.insert(file)
        let side = Layout.propThumbnail
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: scale, representationTypes: .thumbnail)
        let image: UIImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.uiImage)
            }
        }
        if let image { images[file] = image }
    }
}

/// An item's picture at a given size. Decorative: the name beside it carries the meaning.
struct PropPicture: View {
    let kind: ItemKind
    /// The symbol's text style when there is no rendered picture.
    var symbolFont: Font = Tokens.Typo.title
    var isSelected = false

    @Environment(\.kitAccent) private var accent
    @Environment(\.displayScale) private var displayScale
    @State private var thumbnails = PropThumbnails.shared

    var body: some View {
        Group {
            if let file = kind.modelFile, let image = thumbnails.images[file] {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .transition(.opacity)
            } else if kind.isBackdrop {
                RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
                    .fill(kind.swatch)
                    .overlay {
                        Image(systemName: kind.symbol)
                            .font(symbolFont)
                            .foregroundStyle(Tokens.Palette.onSwatch)
                    }
            } else {
                Image(systemName: kind.symbol)
                    .font(symbolFont)
                    .symbolVariant(isSelected ? .fill : .none)
                    .foregroundStyle(isSelected ? AnyShapeStyle(accent.fill) : AnyShapeStyle(Tokens.Palette.ink))
            }
        }
        .accessibilityHidden(true)
        .task(id: kind) {
            if let file = kind.modelFile { await thumbnails.load(file, scale: displayScale) }
        }
    }
}

private extension ItemKind {
    /// A background's own colour, for its swatch.
    var swatch: Color {
        switch self {
        case .curtain: Tokens.Palette.swatchCurtain
        case .starfield: Tokens.Palette.swatchNight
        case .spotlight: Tokens.Palette.swatchSpotlight
        default: Tokens.Palette.swatchStudio
        }
    }
}
