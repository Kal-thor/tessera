import QtQuick
import QtTest

// Every file of the applet must compile. Catches load errors (e.g. a property set twice)
// that would otherwise only show up as "Tessera could not start" in the panel.
TestCase {
    name: "AllFilesCompile"
    function test_compile_data() {
        return ["main", "FullRepresentation", "CompactButton", "TileArea", "Tile", "LiveFace", "TileContextMenu", "LauncherBackground", "ConfigAppearance",
                "BackgroundContextMenu", "AppList", "AppRow", "AppContextMenu", "AlphabetGrid", "Rail", "SearchField",
                "SearchView", "SearchResultMenu", "Metrics", "PowerUserActions", "DropPinner", "AppDragSource",
                "NativeMissing", "NativeProbe", "ConfigGeneral", "ConfigTiles", "ConfigLayout", "BarSettings", "LauncherBars", "PlacesPanel", "HighlightOverlay", "IconChoices", "TesseraIcon", "ViewState", "BackupActions", "BackupDialogs", "ConfigBackup", "WindowActivator", "ListSplitter", "TileFreeze", "SlideState", "ResizeEdges", "PanelLabel", "MetaKeyActivation", "CompactButton", "main"].map(n => ({ tag: n, file: n }))
    }
    function test_compile(data) {
        const c = Qt.createComponent("../../package/contents/ui/" + data.file + ".qml", Component.PreferSynchronous)
        if (c.status === Component.Loading) tryCompare(c, "status", Component.Ready)
        verify(c.status === Component.Ready, c.errorString())
    }
}
