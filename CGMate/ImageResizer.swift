//
//  ImageResizer.swift
//  CGMate
//
//  Created by Blake K on 8/3/26.
//


import UIKit

struct ImageResizer {
    // Anthropic downscales anything past 1568px on the long edge anyway,
    // so resizing client-side saves upload time/data with zero quality loss for Claude.
    // Same cap works fine for Gemini and LogMeal too.
    static let maxLongEdge: CGFloat = 1568
    static let jpegQuality: CGFloat = 0.8
    
    static func resizeForUpload(_ image: UIImage) -> Data? {
        let longEdge = max(image.size.width, image.size.height)
        
        guard longEdge > maxLongEdge else {
            return image.jpegData(compressionQuality: jpegQuality)
        }
        
        let scale = maxLongEdge / longEdge
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resizedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        
        return resizedImage.jpegData(compressionQuality: jpegQuality)
    }
}
