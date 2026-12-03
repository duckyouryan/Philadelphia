import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3, let svg = try? String(contentsOfFile: args[1], encoding: .utf8) else {
	FileHandle.standardError.write(Data("usage: gen-icons.swift icon.svg outdir\n".utf8))
	exit(1)
}
let outDir = args[2]

func attr(_ tag: String, _ name: String) -> String? {
	guard let r = tag.range(of: "\(name)=\"[^\"]*\"", options: .regularExpression) else { return nil }
	return String(tag[r].dropFirst(name.count + 2).dropLast())
}

func color(_ hex: String) -> CGColor {
	let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
	return CGColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}

func tags(_ pattern: String) -> [String] {
	let re = try! NSRegularExpression(pattern: pattern)
	return re.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range, in: svg)!]) }
}

let box = attr(tags("<svg[^>]*>")[0], "viewBox")!.split(separator: " ").map { Double($0)! }
let vbW = box[2], vbH = box[3]
let shapes = tags("<(rect|polygon)[^>]*>")

let sizes: [(Int, [Int])] = [(29, [1, 2, 3]), (40, [1, 2, 3]), (50, [1, 2]), (57, [1, 2, 3]), (60, [1, 2, 3]), (72, [1, 2]), (76, [1, 2])]

for (size, scales) in sizes {
	for scale in scales {
		let px = size * scale
		let suffix = scale == 1 ? "" : "@\(scale)x"
		let name = "AppIcon\(size)x\(size)\(suffix).png"
		let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
		ctx.scaleBy(x: CGFloat(Double(px) / vbW), y: CGFloat(Double(px) / vbH))
		for shape in shapes {
			ctx.setFillColor(color(attr(shape, "fill") ?? "#000000"))
			if shape.hasPrefix("<rect") {
				ctx.fill(CGRect(x: 0, y: 0, width: vbW, height: vbH))
			} else {
				let pts = attr(shape, "points")!.split(separator: " ").map { p -> CGPoint in
					let xy = p.split(separator: ",").map { Double($0)! }
					return CGPoint(x: xy[0], y: vbH - xy[1])
				}
				ctx.addLines(between: pts)
				ctx.closePath()
				ctx.fillPath()
			}
		}
		let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/\(name)") as CFURL, UTType.png.identifier as CFString, 1, nil)!
		CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
		CGImageDestinationFinalize(dest)
	}
}
