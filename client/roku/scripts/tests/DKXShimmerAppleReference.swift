import Foundation
import QuartzCore
import CoreGraphics

// Headless, native Core Animation reference for the iOS shimmer geometry.
// Emits premultiplied RGBA so comparisons do not magnify low-alpha rounding.
// macOS color management/dithering is NOT an iOS pixel-parity oracle: this
// exporter intentionally exposes native differences instead of hiding them.
let input = FileHandle.standardInput.readDataToEndOfFile()
let jobs = try JSONSerialization.jsonObject(with: input) as! [[String: Any]]
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
var frames: [[String: Any]] = []
for job in jobs {
    let width = (job["width"] as! NSNumber).doubleValue
    let height = (job["height"] as! NSNumber).doubleValue
    let params = job["params"] as? [String: Any] ?? [:]
    let scale = (job["scale"] as? NSNumber)?.doubleValue ?? 1
    let duration = (params["duration"] as? NSNumber)?.doubleValue ?? 1
    let elapsed = (job["elapsed"] as? NSNumber)?.doubleValue ?? 0
    let progress = (elapsed / duration).truncatingRemainder(dividingBy: 1)
    let suppliedColors = params["colors"] as? [String]
    let suppliedLocations = params["locations"] as? [Double]
    let useSupplied = suppliedColors != nil && suppliedLocations != nil
    let colors = useSupplied ? suppliedColors! : ["#FFE9E9E9", "#FFFBFBFB", "#FFE9E9E9"]
    let locations = useSupplied ? suppliedLocations! : [0, 0.5, 1]
    let gradient = CAGradientLayer()
    gradient.colors = colors.map { color -> CGColor in
        let value = UInt64(color.dropFirst(), radix: 16)!
        let alpha = color.count == 9 ? Double((value >> 24) & 255) / 255 : 1
        return CGColor(
            colorSpace: colorSpace,
            components: [
                Double((value >> 16) & 255) / 255, Double((value >> 8) & 255) / 255,
                Double(value & 255) / 255, alpha
            ]
        )!
    }
    let shift = -locations.max()! + progress * (1 - locations.min()! + locations.max()!)
    gradient.locations = locations.map { NSNumber(value: $0 + shift) }
    let angle = (params["angle"] as? NSNumber)?.doubleValue ?? 0
    let radians = angle * .pi / 180
    let dx = cos(radians), dy = sin(radians)
    let halfLength = 0.5 / max(abs(dx), abs(dy))
    gradient.startPoint = CGPoint(x: 0.5 - dx * halfLength, y: 0.5 - dy * halfLength)
    gradient.endPoint = CGPoint(x: 0.5 + dx * halfLength, y: 0.5 + dy * halfLength)
    let side = max(width, height)
    gradient.frame = CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
    let root = CALayer()
    root.bounds = CGRect(x: 0, y: 0, width: width, height: height)
    root.addSublayer(gradient)
    root.masksToBounds = true
    let corners = params["corner_radius"] as? [String: Double] ?? [:]
    var radii = ["top-left", "top-right", "bottom-right", "bottom-left"].map { (corners[$0] ?? 0) * scale }
    let constraints = [
        (width, radii[0] + radii[1]), (width, radii[3] + radii[2]),
        (height, radii[0] + radii[3]), (height, radii[1] + radii[2])
    ]
    let factor = constraints.filter { $0.1 > 0 }.reduce(1.0) { min($0, $1.0 / $1.1) }
    radii = radii.map { $0 * factor }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: radii[0], y: 0))
    path.addLine(to: CGPoint(x: width - radii[1], y: 0))
    path.addArc(center: CGPoint(x: width - radii[1], y: radii[1]), radius: radii[1], startAngle: -.pi / 2, endAngle: 0, clockwise: false)
    path.addLine(to: CGPoint(x: width, y: height - radii[2]))
    path.addArc(center: CGPoint(x: width - radii[2], y: height - radii[2]), radius: radii[2], startAngle: 0, endAngle: .pi / 2, clockwise: false)
    path.addLine(to: CGPoint(x: radii[3], y: height))
    path.addArc(center: CGPoint(x: radii[3], y: height - radii[3]), radius: radii[3], startAngle: .pi / 2, endAngle: .pi, clockwise: false)
    path.addLine(to: CGPoint(x: 0, y: radii[0]))
    path.addArc(center: CGPoint(x: radii[0], y: radii[0]), radius: radii[0], startAngle: .pi, endAngle: .pi * 1.5, clockwise: false)
    path.closeSubpath()
    let mask = CAShapeLayer()
    mask.path = path
    mask.fillColor = CGColor(gray: 1, alpha: 1)
    root.mask = mask
    let rasterWidth = Int(ceil(width)), rasterHeight = Int(ceil(height))
    var pixels = [UInt8](repeating: 0, count: rasterWidth * rasterHeight * 4)
    pixels.withUnsafeMutableBytes { memory in
        let context = CGContext(
            data: memory.baseAddress, width: rasterWidth, height: rasterHeight,
            bitsPerComponent: 8, bytesPerRow: rasterWidth * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )!
        root.render(in: context)
    }
    frames.append(["width": rasterWidth, "height": rasterHeight, "pixels": pixels])
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: frames))
