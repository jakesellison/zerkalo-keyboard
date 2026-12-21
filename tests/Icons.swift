import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
guard let bundle = Bundle(url: root.appendingPathComponent("build/Zerkalo.app")) else {
    FileHandle.standardError.write(Data("Run 'make keyboard' before testing the built icons.\n".utf8))
    exit(1)
}
let resources = bundle.resourceURL!
let icon = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as! String
let artwork = resources.appendingPathComponent(icon + ".icns")
precondition(FileManager.default.contentsEqual(atPath: artwork.path, andPath: "assets/Zerkalo.icns"))
let appImage = NSImage(contentsOf: artwork)!
precondition(appImage.representations.contains { $0.pixelsWide == 1024 })
let menu = bundle.object(forInfoDictionaryKey: "tsInputMethodIconFileKey") as! String
let image = bundle.image(forResource: menu)!
print(
    "Menu template", image.isTemplate, "size", image.size, "scales", image.representations.map { $0.pixelsWide }
)
precondition(image.isTemplate)
precondition(image.size == NSSize(width: 18, height: 18))
let reps =
    NSBitmapImageRep.imageReps(with: try Data(contentsOf: resources.appendingPathComponent(menu)))
    as! [NSBitmapImageRep]
precondition(reps.count == 2)
for scale in 1...2 {
    let file = scale == 1 ? "ZerkaloTemplate.png" : "ZerkaloTemplate@2x.png"
    let source = NSBitmapImageRep(
        data: try Data(contentsOf: root.appendingPathComponent("assets/ZerkaloTemplate.imageset/" + file)))!
    let rep = reps.first { $0.pixelsWide == 18 * scale }!
    precondition(
        rep.size == image.size && source.pixelsWide == rep.pixelsWide && source.pixelsHigh == rep.pixelsHigh)
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            let a = source.colorAt(x: x, y: y)!, b = rep.colorAt(x: x, y: y)!
            precondition(a.alphaComponent == b.alphaComponent, "Changed template coverage")
        }
    }
}
print("App icon and both menu template masks verified")
