// qrread.swift <png>: prints what the QR code in the picture says (CIDetector), so a test reads the phone link from
// its own picture of the sheet instead of the clipboard, which belongs to the person at the Mac. Exit 1: none found.
import CoreImage
import Foundation
guard CommandLine.arguments.count == 2, let image = CIImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])) else {
    print("usage: qrread.swift <png>"); exit(2)
}
let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
let found = detector?.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString } ?? []
guard let first = found.first else { exit(1) }
print(first)
