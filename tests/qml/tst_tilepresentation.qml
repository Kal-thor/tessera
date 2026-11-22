import QtQuick
import QtTest
import "../../package/contents/ui" as UI

TestCase {
    id: test
    name: "TilePresentation"
    when: windowShown
    width: 1200; height: 800
    visible: true
    function i18nc(context, text) { return text }
    function i18ncp(context, singular, plural, count) {
        let s = (count === 1 ? singular : plural).replace("%1", count)
        for (let i = 4; i < arguments.length; ++i) s = s.replace("%" + (i - 2), arguments[i])
        return s
    }
    UI.Metrics { id: metrics }
    QtObject {
        id: model
        property bool manualPlacement: false
        property bool readOnly: false
        property bool ready: true
        property int tileCount: 0
        property var groups: []
    }
    UI.TileArea { id: area; anchors.fill: parent; metrics: metrics; tileModel: model; maxColumns: 3 }
    function starters(item, result) {
        if (item.objectName === "newGroupStarter") result.push(item)
        for (let child of item.children) starters(child, result)
        return result
    }
    UI.Tile {
        id: smallTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 1, h: 1, type: "app", size: "small", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: ""})
    }
    function appIcon(item) {
        if (item.source !== undefined && item.source.toString() === "utilities-terminal") return item
        for (let child of item.children) {
            const found = appIcon(child)
            if (found) return found
        }
        return null
    }
    UI.Metrics { id: scaled }
    UI.Tile {
        id: scaledMedium
        metrics: scaled
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: ""})
    }
    function test_tileScale() {
        const base = metrics.cell
        compare(scaled.tileScale, 1)
        compare(scaled.cell, base)
        scaled.tileScale = 1.5
        compare(scaled.cell, base * 1.5 === Math.round(base * 1.5) ? base * 1.5 : Math.round(base * 1.5))
        compare(scaled.groupWidth, 6 * scaled.cell + 5 * scaled.cellGap, "groups scale with the cells")
        compare(scaledMedium.width, 2 * scaled.cell + scaled.cellGap, "tiles follow")
        const icon = appIcon(scaledMedium)
        verify(icon.width >= scaledMedium.width * 0.6, "icon scales with the tile")
        scaled.tileScale = 0.7
        compare(scaled.cell, Math.round(base * 0.7))
        scaled.tileScale = 5                       // out of range is clamped
        compare(scaled.cell, base * 1.5 === Math.round(base * 1.5) ? base * 1.5 : Math.round(base * 1.5))
        scaled.tileScale = 0
        compare(scaled.cell, Math.round(base * 0.7))
        scaled.tileScale = 1
    }
    UI.Metrics { id: frac }
    function test_fractionalScalingSnapsToPixels_data() {
        const rows = []
        for (const d of [1, 1.25, 1.5, 1.75, 2])
            for (const s of [0.7, 0.85, 1, 1.15, 1.3, 1.5]) rows.push({ tag: d + "x @" + s, dpr: d, scale: s })
        return rows
    }
    function test_fractionalScalingSnapsToPixels(data) {
        frac.dpr = data.dpr
        frac.tileScale = data.scale
        const whole = (v) => Math.abs(v * data.dpr - Math.round(v * data.dpr)) < 1e-6
        verify(whole(frac.cell), "cell " + frac.cell * data.dpr + " physical px")
        verify(whole(frac.cellGap), "gap " + frac.cellGap * data.dpr + " physical px")
        verify(whole(frac.groupGap), "group gap")
        verify(frac.cellGap * data.dpr >= 2, "gap stays visible")
        frac.dpr = 1
        frac.tileScale = 1
    }
    function test_smallIconFillsTile() {
        const icon = appIcon(smallTile)
        verify(icon !== null)
        verify(icon.width >= smallTile.width * 0.75, "Small icon should use at least 75% of the tile width")
        verify(icon.width <= smallTile.width - 4, "Keep an inset around the icon")
        compare(icon.height, icon.width)
    }
    UI.Tile {
        id: mediumTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: ""})
    }
    function test_mediumIconLargerWithLabelSpace() {
        const icon = appIcon(mediumTile)
        verify(icon !== null)
        verify(icon.width >= mediumTile.width * 0.60, "Medium icon should fill at least 60% of tile width")
        verify(icon.width <= mediumTile.width * 0.72, "Keep room for label and padding")
        compare(icon.width, icon.height)
        verify(icon.y >= 0)
        verify(icon.y + icon.height < mediumTile.height - 18, "Icon must leave a label band")
    }
    UI.Tile {
        id: wideTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 4, h: 2, type: "app", size: "wide", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: ""})
    }
    UI.Tile {
        id: largeTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 4, h: 4, type: "app", size: "large", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: ""})
    }
    function test_wideIconScalesWithHeight() {
        const icon = appIcon(wideTile)
        verify(icon.width >= wideTile.height * 0.60, "Wide icon should fill at least 60% of tile height")
        verify(icon.y + icon.height < wideTile.height - 18, "Icon must leave a label band")
    }
    function test_largeIconScales() {
        const icon = appIcon(largeTile)
        verify(icon.width >= largeTile.width * 0.45, "Large icon should be at least 45% of the tile")
        verify(icon.width <= largeTile.width * 0.6)
        verify(icon.y + icon.height < largeTile.height - 18, "Icon must leave a label band")
    }
    // Folder previews: each of the four mini icons scales with the tile.
    function folderData(size, w, h) {
        return {x: 0, y: 0, w: w, h: h, type: "folder", size: size, installed: true, name: "", count: 4, color: "",
                preview: ["utilities-terminal", "utilities-terminal", "utilities-terminal", "utilities-terminal"], iconName: ""}
    }
    UI.Tile { id: smallFolder; metrics: metrics; tileData: test.folderData("small", 1, 1) }
    UI.Tile { id: mediumFolder; metrics: metrics; tileData: test.folderData("medium", 2, 2) }
    UI.Tile { id: largeFolder; metrics: metrics; tileData: test.folderData("large", 4, 4) }
    function test_folderPreviewScales_data() {
        return [
            { tag: "small", tile: smallFolder, min: 0.32 },
            { tag: "medium", tile: mediumFolder, min: 0.28 },
            { tag: "large", tile: largeFolder, min: 0.22 * 1.2 }
        ]
    }
    function test_folderPreviewScales(data) {
        const icon = appIcon(data.tile)
        verify(icon !== null)
        verify(icon.width >= data.tile.width * data.min,
               "preview icon " + icon.width + " too small for tile " + data.tile.width)
        const grid = icon.parent
        verify(grid.width <= data.tile.width - 4 && grid.height <= data.tile.height - 4, "preview must fit inside the tile")
    }
    function bgImage(item) {
        if (item.objectName === "tileBackgroundImage") return item
        for (let child of item.children) {
            const found = bgImage(child)
            if (found) return found
        }
        return null
    }
    UI.Tile {
        id: imageTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true, name: "Img",
                    iconName: "utilities-terminal", color: "#ffffff",
                    image: Qt.resolvedUrl("data/large-light.png")})
    }
    UI.Tile {
        id: brokenImageTile
        metrics: metrics
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true, name: "Img",
                    iconName: "utilities-terminal", color: "", image: "file:///nonexistent/tessera.png"})
    }
    function test_backgroundImage() {
        const img = bgImage(imageTile)
        verify(img !== null, "tile with an image shows it")
        tryCompare(img, "status", Image.Ready, 5000)
        verify(img.visible)
        // decoded at tile size, not 3840x2160
        verify(img.sourceSize.width <= imageTile.width * 4 && img.sourceSize.width > 0)
        // light colour, but the image is under the label, so text stays white
        compare(imageTile.fg, Qt.color("white"))
    }
    function test_brokenImageFallsBackToColour() {
        const img = bgImage(brokenImageTile)
        verify(img !== null)
        tryCompare(img, "status", Image.Error, 5000)
        verify(!img.visible, "missing file: plain colour tile")
    }
    function named(item, name) {
        if (item.objectName === name) return item
        for (let child of item.children) {
            const found = named(child, name)
            if (found) return found
        }
        return null
    }
    UI.Metrics { id: styled; tileOpacity: 0.5; tileRadius: 8; labelOverlay: true }
    UI.Tile {
        id: styledTile
        metrics: styled
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: "#2980b9"})
    }
    UI.Tile {
        id: styledImageTile
        metrics: styled
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true, name: "Img",
                    iconName: "utilities-terminal", color: "",
                    image: Qt.resolvedUrl("data/large-light.png")})
    }
    function test_backgroundTransparency() {
        const bg = named(styledTile, "tileBackground")
        verify(bg !== null)
        fuzzyCompare(bg.color.a * bg.opacity, 0.5, 0.02)
        compare(appIcon(styledTile).opacity, 1, "icon is not faded, only the background")
        const plainBg = named(mediumTile, "tileBackground")
        fuzzyCompare(plainBg.color.a * plainBg.opacity, 1, 0.01)
        const img = bgImage(styledImageTile)
        tryCompare(img, "status", Image.Ready, 5000)
        fuzzyCompare(named(styledImageTile, "tileImageLayer").opacity, 0.5, 0.02)
    }
    function test_roundedCorners() {
        compare(named(styledTile, "tileBackground").radius, 8)
        compare(named(styledTile, "tileFocusFrame").radius, 8)
        compare(named(mediumTile, "tileBackground").radius, 0)
        verify(named(styledImageTile, "tileImageLayer").layer.enabled, "pictures are clipped to the rounded shape")
        verify(!named(imageTile, "tileImageLayer").layer.enabled, "no mask cost for square tiles")
    }
    function test_labelOverIcon() {
        const icon = appIcon(styledTile)
        const label = named(styledTile, "tileLabel")
        const plain = appIcon(mediumTile)
        verify(icon.width > plain.width * 1.15, "overlay mode uses more of the tile for the icon: "
               + icon.width + " vs " + plain.width)
        verify(icon.width <= styledTile.width * 0.85)
        verify(label.y < icon.y + icon.height, "label overlaps the bottom of the icon")
        verify(label.y + label.height <= styledTile.height)
        verify(named(styledTile, "tileLabelBacking").visible, "backing keeps the label readable")
        verify(!named(mediumTile, "tileLabelBacking").visible)
    }
    UI.Metrics { id: noBand; labelOverlay: true; labelBand: false }
    UI.Tile {
        id: noBandTile
        metrics: noBand
        tileData: ({x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true,
                    name: "Terminal", iconName: "utilities-terminal", color: "#2980b9"})
    }
    function test_labelBandCanBeHidden() {
        verify(!named(noBandTile, "tileLabelBacking").visible, "no band when turned off")
        const label = named(noBandTile, "tileLabel")
        verify(label.visible)
        compare(label.style, Text.Outline, "name keeps an outline so it stays readable without the band")
        verify(appIcon(noBandTile).width > appIcon(mediumTile).width * 1.15, "still the larger icon")
    }
    UI.Metrics { id: noCount; showFolderCount: false }
    UI.Tile { id: unnamedFolder; metrics: metrics; tileData: test.folderData("medium", 2, 2) }
    UI.Tile { id: unnamedNoCount; metrics: noCount; tileData: test.folderData("medium", 2, 2) }
    UI.Tile { id: namedNoCount; metrics: noCount; tileData: Object.assign(test.folderData("medium", 2, 2), { name: "Dev" }) }
    function test_folderAccessibleName() {
        compare(unnamedFolder.Accessible.name, "Folder, 4 tiles")
        compare(namedNoCount.Accessible.name, "Folder Dev, 4 tiles")
    }
    function test_folderLabel() {
        compare(named(unnamedFolder, "tileLabel").text, "4 apps")
        compare(named(unnamedNoCount, "tileLabel").text, "", "count hidden")
        compare(named(namedNoCount, "tileLabel").text, "Dev", "the name replaces the count")
    }
    function test_nearestStarterOnly() {
        area.extEnter(area.mapToItem(null, 600, 100))
        wait(30)
        let boxes = starters(area, [])
        compare(boxes.length, 3)
        compare(boxes.filter(b => b.visible && b.opacity > 0).length, 1)
        const middle = boxes[1].mapToItem(null, boxes[1].width / 2, boxes[1].height / 2)
        area.updateDrag(middle)
        compare(boxes.filter(b => b.visible && b.opacity > 0)[0], boxes[1])
        const right = boxes[2].mapToItem(null, boxes[2].width / 2, boxes[2].height / 2)
        area.updateDrag(right)
        compare(boxes.filter(b => b.visible && b.opacity > 0)[0], boxes[2])
        compare(area.hitTest(right).column, 2)
        area.extLeave()
        compare(boxes.filter(b => b.visible && b.opacity > 0).length, 0)
    }
    // the new-group target looks like an empty group: a header, and the tile's spot under it
    function test_newGroupLooksLikeAnEmptyGroup() {
        area.extEnter(area.mapToItem(null, 600, 100))
        wait(30)
        const box = starters(area, []).find(b => b.visible && b.opacity > 0)
        verify(box)
        compare(box.border ? box.border.width : 0, 0, "no box around it")
        const title = named(box, "newGroupHeader")
        verify(title && title.visible)
        compare(title.text, "Name group")
        compare(title.horizontalAlignment, Text.AlignLeft, "where a group title sits")
        const spot = named(box, "newGroupSpot")
        area.updateDrag(box.mapToItem(null, box.width / 2, box.height + area.step * 4))   // well below it
        verify(area.hover.zone !== "newgroup")
        verify(!spot.visible, "the tile's spot shows only when the drop would go there")
        area.updateDrag(box.mapToItem(null, box.width / 2, box.height / 2))
        compare(area.hover.zone, "newgroup")
        verify(spot.visible)
        compare(spot.width, area.drag.w * area.step - metrics.cellGap)
        verify(spot.y >= title.y + title.height, "below the header")
        area.extLeave()
    }
}
