//
//  ImageResizer.swift
//  CGMate
//
//  Resizes & compresses food photos before AI upload to minimize token/credit usage.
//

import UIKit

enum ImageCompressionMode: String, CaseIterable, Identifiable {
    case eco
    case balanced
    case detailed

    static let storageKey = "plusImageCompressionMode"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .eco: return "Eco (512px · Lowest Tokens)"
        case .balanced: return "Balanced (768px)"
        case .detailed: return "Detailed (1280px)"
        }
    }

    var maxLongEdge: CGFloat {
        switch self {
        case .eco: return 512
        case .balanced: return 768
        case .detailed: return 1280
        }
    }

    var jpegQuality: CGFloat {
        switch self {
        case .eco: return 0.45
        case .balanced: return 0.60
        case .detailed: return 0.75
        }
    }

    static var current: ImageCompressionMode {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return ImageCompressionMode(rawValue: raw) ?? .eco
    }
}

struct ImageResizer {
    static var maxLongEdge: CGFloat { ImageCompressionMode.current.maxLongEdge }
    static var jpegQuality: CGFloat { ImageCompressionMode.current.jpegQuality }

    static func resizeForUpload(_ image: UIImage, mode: ImageCompressionMode = .current) -> Data? {
        let longEdge = max(image.size.width, image.size.height)
        let targetMax = mode.maxLongEdge
        let quality = mode.jpegQuality

        guard longEdge > targetMax else {
            return image.jpegData(compressionQuality: quality)
        }

        let scale = targetMax / longEdge
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resizedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }

        return resizedImage.jpegData(compressionQuality: quality)
    }
}
