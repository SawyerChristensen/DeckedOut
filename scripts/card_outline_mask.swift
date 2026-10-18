// Writes a grayscale mask of a card's outline: white inside `CardFace`'s shape (a continuous
// rounded rectangle, its corners 10% of the width), black outside, anti-aliased at the edge.
// SwiftUI's continuous corner has no published formula, so this draws SwiftUI's own path.
// Used by round_card_backs.py.
//
//     swift scripts/card_outline_mask.swift <width> <height> <out.png>
import SwiftUI
import AppKit

let args = CommandLine.arguments
let width = Int(args[1])!, height = Int(args[2])!
let outline = RoundedRectangle(cornerRadius: CGFloat(width) * 0.1, style: .continuous)
    .path(in: CGRect(x: 0, y: 0, width: width, height: height))
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
context.setFillColor(gray: 1, alpha: 1)
// The shape is symmetric, so Core Graphics' flipped y needs no correcting.
context.addPath(outline.cgPath)
context.fillPath()
let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: args[3]))
