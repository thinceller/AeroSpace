extension MonitorInfo {
    @MainActor
    var visibleRectPaddedByOuterGaps: Rect {
        let topLeft = visibleRect.topLeftCorner
        let gaps = ResolvedGaps(gaps: config.gaps, monitor: self)
        let physical = physicalVisibleRect
        // A side facing the sibling region of a split display gets half the inner gap, so the regions are an inner gap apart
        let halfH = gaps.inner.horizontal.toDouble() / 2
        let halfV = gaps.inner.vertical.toDouble() / 2
        let left = visibleRect.minX > physical.minX ? halfH : gaps.outer.left.toDouble()
        let right = visibleRect.maxX < physical.maxX ? halfH : gaps.outer.right.toDouble()
        let top = visibleRect.minY > physical.minY ? halfV : gaps.outer.top.toDouble()
        let bottom = visibleRect.maxY < physical.maxY ? halfV : gaps.outer.bottom.toDouble()
        return Rect(
            topLeftX: topLeft.x + left,
            topLeftY: topLeft.y + top,
            width: visibleRect.width - left - right,
            height: visibleRect.height - top - bottom,
        )
    }

    @MainActor var monitorId_oneBased: Int? {
        let sorted = globalSortedMonitorInfos
        let origin = self.rect.topLeftCorner
        return sorted.firstIndex { $0.rect.topLeftCorner == origin }.map { $0 + 1 }
    }
}
