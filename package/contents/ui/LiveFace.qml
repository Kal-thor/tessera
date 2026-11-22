// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami

// Live content of a tile: the frames of a validated feed, drawn by fixed templates.
// Feed strings are always plain text; images are local files decoded at tile size.
Item {
    id: live
    property var metrics: null
    readonly property font normalFont: metrics && metrics.launcherFont ? metrics.launcherFont : Kirigami.Theme.defaultFont
    readonly property font smallFont: metrics && metrics.smallFont ? metrics.smallFont : Kirigami.Theme.smallFont
    readonly property real fontScale: normalFont.pointSize / Kirigami.Theme.defaultFont.pointSize
    property var feedData: ({})          // LiveFeed.data (not "data": that's Item's children)
    property string size: "medium"
    property color fg: "white"
    property real bottomReserve: 0        // the name strip at the bottom
    property bool running: true           // popup visible: flip only then
    property bool flipAnimation: true     // setting; off = cross-fade
    readonly property bool instant: Kirigami.Units.longDuration === 0   // system: no animations
    readonly property var frames: feedData && feedData.frames ? feedData.frames : []
    readonly property string templ: feedData && feedData.template ? feedData.template : "text"
    property int index: 0
    readonly property alias flipTimer: flipTimer
    readonly property Item shown: aIsFront ? frameA : frameB
    property bool aIsFront: true
    readonly property string spoken: {      // for screen readers
        const f = frames[index]
        if (!f) return ""
        return [f.count >= 0 ? String(f.count) : "", f.title].concat(f.text || []).filter(s => s).join(", ")
    }

    onFramesChanged: {
        if (index >= frames.length) index = 0
        frameA.frame = frames[index] || null
        aIsFront = true
        frameA.opacity = 1; frameB.opacity = 0
        rotA.angle = 0; rotB.angle = 90
    }

    Timer {
        id: flipTimer
        interval: Math.max(5, (live.feedData && live.feedData.flipInterval) || 8) * 1000
        repeat: true
        running: live.running && live.frames.length > 1 && live.visible
        onTriggered: live.next()
    }

    function next() {
        if (frames.length < 2) return
        index = (index + 1) % frames.length
        const incoming = aIsFront ? frameB : frameA
        const outgoing = aIsFront ? frameA : frameB
        incoming.frame = frames[index]
        aIsFront = !aIsFront
        flipAnim.stop(); fadeAnim.stop()
        if (instant) {
            incoming.opacity = 1; outgoing.opacity = 0
            incoming.rot.angle = 0
        } else if (flipAnimation) {
            flipAnim.outgoing = outgoing
            flipAnim.incoming = incoming
            flipAnim.start()
        } else {
            incoming.rot.angle = 0
            fadeAnim.outgoing = outgoing
            fadeAnim.incoming = incoming
            fadeAnim.start()
        }
    }

    // flip upwards around the horizontal axis: the old frame turns away, the new one turns in
    SequentialAnimation {
        id: flipAnim
        property Item outgoing
        property Item incoming
        ScriptAction { script: { flipAnim.incoming.rot.angle = -90; flipAnim.incoming.opacity = 1 } }
        NumberAnimation { target: flipAnim.outgoing ? flipAnim.outgoing.rot : null; property: "angle"; to: 90; duration: Kirigami.Units.longDuration; easing.type: Easing.InQuad }
        ScriptAction { script: flipAnim.outgoing.opacity = 0 }
        NumberAnimation { target: flipAnim.incoming ? flipAnim.incoming.rot : null; property: "angle"; to: 0; duration: Kirigami.Units.longDuration; easing.type: Easing.OutQuad }
    }
    ParallelAnimation {
        id: fadeAnim
        property Item outgoing
        property Item incoming
        NumberAnimation { target: fadeAnim.outgoing; property: "opacity"; to: 0; duration: Kirigami.Units.longDuration * 2 }
        NumberAnimation { target: fadeAnim.incoming; property: "opacity"; to: 1; duration: Kirigami.Units.longDuration * 2 }
    }

    LiveFrame {
        id: frameA
        objectName: "liveFrameA"
        rot: rotA
        transform: Rotation { id: rotA; origin.y: frameA.height / 2; axis { x: 1; y: 0; z: 0 } }
    }
    LiveFrame {
        id: frameB
        objectName: "liveFrameB"
        opacity: 0
        rot: rotB
        transform: Rotation { id: rotB; angle: 90; origin.y: frameB.height / 2; axis { x: 1; y: 0; z: 0 } }
    }

    // ---- one frame, laid out by template and tile size ----
    component LiveFrame: Item {
        id: fr
        property var frame: null
        property Rotation rot
        anchors.fill: parent
        anchors.bottomMargin: live.bottomReserve
        visible: opacity > 0 && frame !== null
        readonly property bool big: live.size === "large"
        readonly property bool wide: live.size === "wide" || live.size === "large"
        readonly property bool useImage: frame && frame.image && (live.templ === "image" || live.templ === "peek")
        readonly property real pad: Kirigami.Units.smallSpacing * 2
        readonly property var lines: frame && frame.text ? frame.text : []
        readonly property real avail: height - 2 * pad              // inside the margins, above the name
        FontMetrics { id: smallFm; font: live.smallFont }
        FontMetrics { id: defFm; font: live.normalFont }
        FontMetrics { id: titleFm; font: liveTitle.font }
        readonly property real lineH: (big ? defFm.height : smallFm.height)
        // how many whole lines fit below a header of height h
        function joinToFit(ls, n) {
            if (n <= 0 || ls.length <= n) return ls.slice(0, Math.max(0, n))
            return ls.slice(0, n - 1).concat([ls.slice(n - 1).join(" · ")])
        }
        function fit(h, spacing) { return Math.max(0, Math.floor((avail - h + (spacing || 0)) / (lineH + (spacing || 0)))) }

        Image { // image / peek: picture with the title over a scrim
            objectName: "liveImage"
            anchors.fill: parent
            anchors.bottomMargin: -live.bottomReserve
            visible: fr.useImage
            source: fr.useImage ? "file://" + fr.frame.image : ""
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.ceil(width * Screen.devicePixelRatio)
            sourceSize.height: Math.ceil(height * Screen.devicePixelRatio)
            clip: true
        }

        // glance: one big value (clock time, temperature…) with caption lines
        ColumnLayout {
            visible: live.templ === "glance" && !fr.useImage
            anchors { fill: parent; margins: fr.pad }
            spacing: 0
            RowLayout {
                id: glanceRow
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    objectName: "liveIcon"
                    visible: !!(fr.frame && fr.frame.icon) && live.templ === "glance"
                    source: fr.frame && fr.frame.icon ? fr.frame.icon : ""
                    Layout.preferredWidth: Math.round(glanceValue.font.pixelSize * 1.25)
                    Layout.preferredHeight: Layout.preferredWidth
                    color: live.fg
                    isMask: false
                }
                Text {
                    id: glanceValue
                    objectName: "liveGlanceValue"
                    Layout.fillWidth: true
                    text: fr.frame ? fr.frame.title : ""
                    textFormat: Text.PlainText
                    color: live.fg
                    font.pixelSize: Math.round(fr.height * (fr.big ? 0.22 : fr.wide ? 0.32 : 0.3) * live.fontScale)
                    font.family: live.normalFont.family
                    font.weight: Font.Light
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    elide: Text.ElideRight
                }
            }
            Repeater {
                // captions that don't fit join the last line that does ("Monday · November 2")
                model: live.templ === "glance" ? fr.joinToFit(fr.lines, Math.min(fr.fit(glanceRow.height), fr.big ? 5 : 2)) : []
                Text {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData
                    textFormat: Text.PlainText
                    color: live.fg
                    opacity: 0.85
                    font: fr.big ? live.normalFont : live.smallFont
                    elide: Text.ElideRight
                }
            }
            Item { Layout.fillHeight: true }
        }

        // counter: a big number beside the title and lines
        RowLayout {
            visible: live.templ === "counter" && !fr.useImage
            anchors { fill: parent; margins: fr.pad }
            spacing: fr.pad
            Text {
                objectName: "liveCount"
                Layout.alignment: Qt.AlignTop
                text: fr.frame && fr.frame.count >= 0 ? String(fr.frame.count) : ""
                textFormat: Text.PlainText
                color: live.fg
                font.pixelSize: Math.round(fr.height * (fr.wide && !fr.big ? 0.55 : 0.4) * live.fontScale)
                font.family: live.normalFont.family
                font.weight: Font.Light
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: fr.wide || !(fr.frame && fr.frame.count >= 0)
                spacing: 0
                Text {
                    id: counterTitle
                    font.family: live.normalFont.family
                    font.pointSize: live.normalFont.pointSize
                    Layout.fillWidth: true
                    text: fr.frame ? fr.frame.title : ""
                    textFormat: Text.PlainText
                    color: live.fg
                    font.bold: true
                    elide: Text.ElideRight
                }
                Repeater {
                    model: live.templ === "counter" ? fr.lines.slice(0, fr.fit(counterTitle.height)) : []
                    Text {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData
                        textFormat: Text.PlainText
                        color: live.fg
                        font: fr.big ? live.normalFont : live.smallFont
                        elide: Text.ElideRight
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // text / list / peek (text side) / image without a picture: title + lines
        ColumnLayout {
            visible: (live.templ === "text" || live.templ === "list" || ((live.templ === "image" || live.templ === "peek") && !fr.useImage))
            anchors { fill: parent; margins: fr.pad }
            spacing: live.templ === "list" ? Kirigami.Units.smallSpacing / 2 : 0
            clip: true
            id: textCol
            readonly property real titleH: titleRow.visible ? titleRow.height + spacing : 0
            // a single line wraps over the lines that fit; several lines show as many as fit
            readonly property int fitCount: fr.fit(titleH, spacing)
            RowLayout {
                id: titleRow
                Layout.fillWidth: true
                visible: liveTitle.text !== "" || textIcon.visible
                spacing: Kirigami.Units.smallSpacing
                TextMetrics {
                    id: firstWord
                    font: liveTitle.font
                    text: fr.frame && fr.frame.title ? fr.frame.title.split(/\s+/)[0] : ""
                }
                Kirigami.Icon {
                    id: textIcon
                    objectName: "liveIcon"
                    // the title's first word must fit beside it; otherwise the title wins
                    visible: !!(fr.frame && fr.frame.icon) && live.templ !== "glance" && live.templ !== "counter"
                             && firstWord.advanceWidth <= titleRow.width - Layout.preferredWidth - titleRow.spacing
                    source: fr.frame && fr.frame.icon ? fr.frame.icon : ""
                    Layout.preferredWidth: Math.round(defFm.height * (fr.big ? 2 : 1.5))
                    Layout.preferredHeight: Layout.preferredWidth
                    isMask: false
                }
                Text {
                    id: liveTitle
                    objectName: "liveTitle"
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: fr.frame ? fr.frame.title : ""
                    textFormat: Text.PlainText
                    color: live.fg
                    font.bold: true
                    font.family: live.normalFont.family
                    font.pointSize: fr.big ? live.normalFont.pointSize * 1.3 : live.normalFont.pointSize
                    // a second title line only when the first detail line still fits below it
                    // (a calendar's time matters more than the end of the event's name)
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: fr.avail >= 2 * titleFm.height + (fr.lines.length > 0 ? fr.lineH : 0) ? 2 : 1
                    elide: Text.ElideRight
                }
            }
            Repeater {
                model: live.templ === "text" && fr.lines.length === 1 ? fr.lines : fr.lines.slice(0, textCol.fitCount)
                Text {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    text: (live.templ === "list" ? "• " : "") + modelData
                    textFormat: Text.PlainText
                    color: live.fg
                    opacity: 0.9
                    font: fr.big ? live.normalFont : live.smallFont
                    wrapMode: live.templ === "text" && fr.lines.length === 1 ? Text.Wrap : Text.NoWrap
                    maximumLineCount: live.templ === "text" && fr.lines.length === 1 ? Math.max(1, textCol.fitCount) : 1
                    visible: textCol.fitCount > 0
                    elide: Text.ElideRight
                }
            }
            Item { Layout.fillHeight: true }
        }

        // image / peek frame with a picture: title over a scrim
        Rectangle {
            visible: fr.useImage && fr.frame.title !== ""
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: -live.bottomReserve }
            height: imgTitle.height + fr.pad * 2 + live.bottomReserve
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.55) }
            }
            Text {
                id: imgTitle
                font.family: live.normalFont.family
                font.pointSize: live.normalFont.pointSize
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: fr.pad; topMargin: fr.pad * 1.5 }
                text: fr.frame ? fr.frame.title : ""
                textFormat: Text.PlainText
                color: "white"
                font.bold: true
                elide: Text.ElideRight
            }
        }
    }
}
