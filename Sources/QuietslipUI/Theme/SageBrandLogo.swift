import AppKit
import Foundation
import SwiftUI

public enum SageBrandAssets {
    public static var brandLogoURL: URL? {
        Bundle.module.url(forResource: "BrandLogo", withExtension: "png")
            ?? Bundle.module.url(
                forResource: "BrandLogo",
                withExtension: "png",
                subdirectory: "Resources"
            )
    }

    public static let brandLogoImage: NSImage? = {
        guard let url = brandLogoURL else { return nil }
        return NSImage(contentsOf: url)
    }()
}

public struct SageBrandLogo: View {
    public let size: CGFloat
    public let cornerRadius: CGFloat
    private let imageOverride: NSImage?
    private let usesBundledImage: Bool

    public init(
        size: CGFloat,
        cornerRadius: CGFloat,
        imageOverride: NSImage? = nil,
        usesBundledImage: Bool = true
    ) {
        self.size = size
        self.cornerRadius = cornerRadius
        self.imageOverride = imageOverride
        self.usesBundledImage = usesBundledImage
    }

    internal var resolvedImage: NSImage? {
        imageOverride ?? (usesBundledImage ? SageBrandAssets.brandLogoImage : nil)
    }

    public var body: some View {
        if let image = resolvedImage {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(SageColors.primary)
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "highlighter")
                        .font(.system(size: max(10, round(size * 0.52)), weight: .medium))
                        .foregroundStyle(SageColors.onPrimary)
                }
                .accessibilityHidden(true)
        }
    }
}
