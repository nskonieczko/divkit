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
let modelSpaces: [String: CGColorSpace] = [
    "srgb": colorSpace,
    "linear_srgb": CGColorSpace(name: CGColorSpace.linearSRGB)!,
    "generic_rgb": CGColorSpace(name: "kCGColorSpaceGenericRGB" as CFString)!,
    "generic_linear_rgb": CGColorSpace(name: CGColorSpace.genericRGBLinear)!,
    "display_p3": CGColorSpace(name: CGColorSpace.displayP3)!,
    "adobe_rgb": CGColorSpace(name: CGColorSpace.adobeRGB1998)!,
    "rec709": CGColorSpace(name: CGColorSpace.itur_709)!
]
if CommandLine.arguments.contains("--profiles") {
    let profiles = modelSpaces.mapValues { space in
        ["name": space.name as String? ?? "", "icc": (space.copyICCData()! as Data).base64EncodedString()]
    }
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: profiles))
    exit(0)
}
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
    let sourceColors = colors.map { color -> CGColor in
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
    gradient.colors = sourceColors
    let shift = -locations.max()! + progress * (1 - locations.min()! + locations.max()!)
    // render(in:) ignores animations, and assigning animated negative/>1
    // locations directly is outside the public property's contract. Moving
    // both endpoints by shift*(end-start) is exactly the same linear field,
    // while retaining legal native stop locations and native color sampling.
    gradient.locations = locations.map { NSNumber(value: $0) }
    let angle = (params["angle"] as? NSNumber)?.doubleValue ?? 0
    let radians = angle * .pi / 180
    let dx = cos(radians), dy = sin(radians)
    let halfLength = 0.5 / max(abs(dx), abs(dy))
    gradient.startPoint = CGPoint(
        x: 0.5 - dx * halfLength + shift * dx * halfLength * 2,
        y: 0.5 - dy * halfLength + shift * dy * halfLength * 2
    )
    gradient.endPoint = CGPoint(
        x: 0.5 + dx * halfLength + shift * dx * halfLength * 2,
        y: 0.5 + dy * halfLength + shift * dy * halfLength * 2
    )
    let side = max(width, height)
    gradient.frame = CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
    let root = CALayer()
    root.bounds = CGRect(x: 0, y: 0, width: width, height: height)
    root.addSublayer(gradient)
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
    if job["unmasked"] as? Bool != true, params["corner_radius"] != nil {
        if radii.dropFirst().allSatisfy({ $0 == radii[0] }) {
            root.cornerRadius = min(radii[0], min(width, height) / 2)
            root.masksToBounds = true
        } else {
            root.mask = mask
        }
    }
    let rasterWidth = Int(ceil(width)), rasterHeight = Int(ceil(height))
    let density = (job["referenceScale"] as? NSNumber)?.intValue ?? 1
    precondition(density >= 1 && density <= 65 && density % 2 == 1)
    var bitmap = [UInt8](repeating: 0, count: rasterWidth * rasterHeight * density * density * 4)
    bitmap.withUnsafeMutableBytes { memory in
        let context = CGContext(
            data: memory.baseAddress, width: rasterWidth * density, height: rasterHeight * density,
            bitsPerComponent: 8, bytesPerRow: rasterWidth * density * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )!
        context.scaleBy(x: CGFloat(density), y: CGFloat(density))
        // UIKit coordinates, not AppKit's upward-positive layer coordinates.
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)
        root.render(in: context)
    }
    // At density>1 this is a native high-density point reference, NOT a
    // prediction of a physical GPU pixel's filtering/dither/AA footprint.
    var pixels: [UInt8] = []
    for y in 0..<rasterHeight {
        for x in 0..<rasterWidth {
            let at = ((y * density + density / 2) * rasterWidth * density + x * density + density / 2) * 4
            pixels.append(contentsOf: bitmap[at..<(at + 4)])
        }
    }
    var frame: [String: Any] = ["width": rasterWidth, "height": rasterHeight, "pixels": pixels]
    if let positions = job["modelPositions"] as? [Double], sourceColors.count == 2 {
        var models: [String: [[Int]]] = [:]
        for (name, space) in modelSpaces {
            let first = sourceColors[0].converted(to: space, intent: .defaultIntent, options: nil)!.components!
            let last = sourceColors[1].converted(to: space, intent: .defaultIntent, options: nil)!.components!
            for premultiplied in [false, true] {
                models[name + (premultiplied ? "_premul" : "_straight")] = positions.map { t in
                    let t = CGFloat(t)
                    let a = first[3] * (1 - t) + last[3] * t
                    var components: [CGFloat] = (0..<3).map { channel in
                        premultiplied && a > 0 ?
                            (first[channel] * first[3] * (1 - t) + last[channel] * last[3] * t) / a :
                            first[channel] * (1 - t) + last[channel] * t
                    }
                    components.append(a)
                    let output = CGColor(colorSpace: space, components: components)!
                        .converted(to: colorSpace, intent: .defaultIntent, options: nil)!.components!
                    return (0..<4).map { channel in
                        let value = channel < 3 ? output[channel] * output[3] : output[3]
                        return Int((max(0, min(1, value)) * 255).rounded())
                    }
                }
            }
        }
        frame["models"] = models
        frame["convertedStops"] = modelSpaces.mapValues { space in
            sourceColors.map { $0.converted(to: space, intent: .defaultIntent, options: nil)!.components! }
        }
    }
    frames.append(frame)
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: frames))
