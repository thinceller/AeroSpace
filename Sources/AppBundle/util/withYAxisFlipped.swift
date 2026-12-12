import Foundation

extension CGRect {
    var withYAxisFlipped: Rect {
        let mainMonitorHeight: CGFloat = physicalMainMonitorInfo.height
        let rect = toRect()
        return rect.with(\.topLeftY, mainMonitorHeight - rect.topLeftY)
    }
}

extension Point {
    var withYAxisFlipped: Point {
        consuming get {
            self.y = physicalMainMonitorInfo.height - self.y
            return self
        }
    }
}
