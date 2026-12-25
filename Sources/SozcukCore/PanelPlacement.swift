import CoreGraphics

public enum PanelPlacement {
    /// Pencereyi imlecin sağ altına koyar; sığmazsa diğer tarafa alır ve ekranın içinde tutar.
    /// Koordinatlar AppKit düzenindedir (y yukarı doğru artar).
    public static func frame(anchor: CGPoint, size: CGSize, visible: CGRect, gap: CGFloat = 14) -> CGRect {
        let width = min(size.width, visible.width), height = min(size.height, visible.height)
        var x = anchor.x + gap
        if x + width > visible.maxX { x = anchor.x - gap - width }
        var y = anchor.y - gap - height
        if y < visible.minY { y = anchor.y + gap }
        x = min(max(x, visible.minX), visible.maxX - width)
        y = min(max(y, visible.minY), visible.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
