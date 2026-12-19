import CoreImage
import CoreML
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum AIUpscale {
    static let tile = 256
    static let overlap = 16
    static let maxSource = 1200

    private static var cached: MLModel?

    static func model() throws -> MLModel {
        if let cached { return cached }
        guard let url = Bundle.main.url(forResource: "SRGeneral", withExtension: "mlmodelc") else { throw ScanError.image }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        let loaded = try MLModel(contentsOf: url, configuration: config)
        cached = loaded
        return loaded
    }

    private static func starts(_ length: Int) -> [Int] {
        guard length > tile else { return [0] }
        var xs = Array(stride(from: 0, through: length - tile, by: tile - overlap))
        if let last = xs.last, last + tile < length { xs.append(length - tile) }
        return xs
    }

    static func enlarge(_ source: URL, progress: ((Double) -> Void)? = nil) throws -> URL {
        guard let image = ArchiveImage.read(source, limit: maxSource)?.cgImage else { throw ScanError.image }
        let width = image.width, height = image.height
        guard width >= 16, height >= 16 else { throw ScanError.image }
        let padW = max(width, tile), padH = max(height, tile)
        var rgba = [UInt8](repeating: 0, count: padW * padH * 4)
        guard let ctx = CGContext(data: &rgba, width: padW, height: padH, bitsPerComponent: 8, bytesPerRow: padW * 4,
                                  space: Imaging.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw ScanError.image }
        ctx.draw(image, in: CGRect(x: 0, y: padH - height, width: width, height: height))

        let model = try model()
        let input = try MLMultiArray(shape: [1, 3, NSNumber(value: tile), NSNumber(value: tile)], dataType: .float32)
        let outW = padW * 4, outH = padH * 4
        var out = [UInt8](repeating: 255, count: outW * outH * 4)
        let ys = starts(padH), xs = starts(padW)
        let total = Double(ys.count * xs.count)
        var done = 0.0
        let plane = tile * tile
        let half = overlap / 2
        for y0 in ys {
            for x0 in xs {
                let ptr = input.dataPointer.bindMemory(to: Float32.self, capacity: plane * 3)
                for y in 0..<tile {
                    for x in 0..<tile {
                        let p = ((y0 + y) * padW + (x0 + x)) * 4
                        let i = y * tile + x
                        ptr[i] = Float32(rgba[p]) / 255
                        ptr[plane + i] = Float32(rgba[p + 1]) / 255
                        ptr[2 * plane + i] = Float32(rgba[p + 2]) / 255
                    }
                }
                let provider = try MLDictionaryFeatureProvider(dictionary: ["input": MLFeatureValue(multiArray: input)])
                guard let result = try model.prediction(from: provider).featureValue(for: "output")?.multiArrayValue else {
                    throw ScanError.image
                }
                let big = tile * 4, bigPlane = big * big
                let cy0 = y0 == 0 ? 0 : half, cx0 = x0 == 0 ? 0 : half
                let cy1 = y0 + tile >= padH ? tile : tile - half, cx1 = x0 + tile >= padW ? tile : tile - half
                let res = result.dataPointer.bindMemory(to: Float32.self, capacity: bigPlane * 3)
                let fp16 = result.dataType == .float16
                #if arch(arm64)
                let half16 = result.dataPointer.bindMemory(to: Float16.self, capacity: bigPlane * 3)
                func value(_ index: Int) -> Float32 { fp16 ? Float32(half16[index]) : res[index] }
                #else
                func value(_ index: Int) -> Float32 { fp16 ? result[index].floatValue : res[index] }
                #endif
                for y in (cy0 * 4)..<(cy1 * 4) {
                    for x in (cx0 * 4)..<(cx1 * 4) {
                        let i = y * big + x
                        let o = ((y0 * 4 + y) * outW + (x0 * 4 + x)) * 4
                        out[o] = UInt8(max(0, min(255, value(i) * 255 + 0.5)))
                        out[o + 1] = UInt8(max(0, min(255, value(bigPlane + i) * 255 + 0.5)))
                        out[o + 2] = UInt8(max(0, min(255, value(2 * bigPlane + i) * 255 + 0.5)))
                    }
                }
                done += 1
                progress?(done / total)
            }
        }
        guard let full = CGContext(data: &out, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: outW * 4,
                                   space: Imaging.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage(),
              let cropped = full.cropping(to: CGRect(x: 0, y: 0, width: width * 4, height: height * 4)) else {
            throw ScanError.image
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("OldPhotoExports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(L.t("file_enlarged") + "-\(UUID().uuidString.prefix(8)).heic")
        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, UTType.heic.identifier as CFString, 1, nil) else {
            throw ScanError.disk
        }
        CGImageDestinationAddImage(dest, cropped, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ScanError.disk }
        return destination
    }
}
