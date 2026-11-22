// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami
import Tessera.Native

// Makes its parent draggable as a system drag (Wayland data device), so an app
// can be dropped on the tile area to pin it, or on the desktop / other apps.
Item {
    id: src
    anchors.fill: parent
    property string storageId           // app (preferred)
    property url url                    // or a file / web URL
    property Item imageItem: null       // what to show under the cursor
    property bool dragEnabled: true
    readonly property bool dragging: handler.active

    function mime() {
        const m = {}
        if (storageId) {
            m["application/x-tessera-app"] = storageId
        }
        // .desktop file / URL so the desktop, Dolphin and other apps accept the drop too
        const u = url.toString() || (storageId ? Launcher.desktopFileUrl(storageId).toString() : "")
        if (u) m["text/uri-list"] = u
        return m
    }

    DragHandler {
        id: handler
        target: null
        enabled: src.dragEnabled && (src.storageId !== "" || src.url.toString() !== "")
        dragThreshold: Kirigami.Units.gridUnit / 2
        // takes the gesture from the click (below) once it's a drag; nothing (the list's
        // Flickable) may take it from the drag
        grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.CanTakeOverFromItems
        onActiveChanged: {
            // lets the menu reveal the tiles while something is dragged out of the list/search
            root.menuDragActive = active
            if (active) {
                const start = () => { helper.Drag.mimeData = src.mime(); helper.Drag.active = true }
                if (src.imageItem) {
                    src.imageItem.grabToImage(result => {
                        if (!handler.active) return
                        helper.Drag.imageSource = result.url
                        start()
                    })
                } else {
                    start()
                }
            } else {
                helper.Drag.active = false
                helper.Drag.imageSource = ""
            }
        }
    }
    // An enabled DragHandler keeps the row (an ItemDelegate) from ever seeing a click, so the
    // click is taken here and handed to the row's own `clicked` (keyboard keeps the row's path).
    TapHandler {
        objectName: "rowClick"
        enabled: handler.enabled && src.parent && typeof src.parent.clicked === "function"
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds    // exclusive: the row can't click a second time
        onTapped: src.parent.clicked()
    }
    Item {
        id: helper
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
        Drag.proposedAction: Qt.CopyAction
        Drag.hotSpot.x: src.imageItem ? src.imageItem.width / 2 : 0
        Drag.hotSpot.y: src.imageItem ? src.imageItem.height / 2 : 0
    }
}
