import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../package/contents/ui" as UI
TestCase {
    name: "LauncherSizes"
    when: windowShown
    visible: true; width: 700; height: 600
    function i18nc(c,t) { return t }
    UI.Metrics { id: metrics }
    ListModel { id: searchFixture; ListElement { display: "Example"; decoration: "application-x-executable"; subtext: "Description"; category: "Apps" } }
    function test_searchConsumesIndependentSize() {
        const c = Qt.createComponent("../../package/contents/ui/SearchView.qml")
        verify(c.status === Component.Ready, c.errorString())
        metrics.searchIconSetting = 56; metrics.fontSizeSetting = 17
        const view = createTemporaryObject(c, this, {metrics:metrics, resultsSource:searchFixture, width:400, height:400})
        verify(view)
        tryVerify(() => findChild(view,"resultIcon") !== null)
        compare(findChild(view,"resultIcon").width, 56)
        compare(findChild(view,"resultName").font.pointSize, 17)
        metrics.searchIconSetting = 0; metrics.fontSizeSetting = 0
    }
    function test_tileAndLiveFonts() {
        metrics.fontSizeSetting = 20; metrics.fontFamilySetting = "monospace"
        const c = Qt.createComponent("../../package/contents/ui/Tile.qml")
        // (a live tile: the live face is only made for those)
        const tile = createTemporaryObject(c, this, {metrics:metrics, tileData: {x:0,y:0,w:2,h:2,type:"live",feed:"tessera.clock",size:"medium",installed:true,name:"Example",iconName:"utilities-terminal",color:""}})
        verify(tile)
        compare(findChild(tile,"tileLabel").font.family, "monospace")
        compare(findChild(tile,"tileLabel").font.pointSize, metrics.smallFont.pointSize)
        tryVerify(() => findChild(tile,"liveFace") !== null)
        compare(findChild(tile,"liveFace").metrics, metrics)
        metrics.fontSizeSetting = 0; metrics.fontFamilySetting = ""
    }
    function test_rowConsumesSizesAndFonts() {
        const c = Qt.createComponent("../../package/contents/ui/AppRow.qml")
        verify(c.status === Component.Ready, c.errorString())
        metrics.appIconSetting = 48; metrics.fontSizeSetting = 18; metrics.fontFamilySetting = "monospace"
        const row = createTemporaryObject(c, this, {metrics:metrics, name:"Example", width:300})
        verify(row)
        compare(findChild(row,"appIcon").width, 48)
        compare(findChild(row,"appName").font.pointSize, 18)
        compare(findChild(row,"appName").font.family, "monospace")
        metrics.appIconSetting = 20
        tryCompare(findChild(row,"appIcon"), "width", 20)
        metrics.appIconSetting = 0; metrics.fontSizeSetting = 0; metrics.fontFamilySetting = ""
    }
    function test_fontsAndClamps() {
        compare(metrics.launcherFont.pointSize, Kirigami.Theme.defaultFont.pointSize)
        metrics.fontSizeSetting = 18; metrics.fontFamilySetting = "monospace"
        compare(metrics.launcherFont.pointSize, 18)
        compare(metrics.launcherFont.family, "monospace")
        verify(metrics.smallFont.pointSize < 18)
        metrics.fontSizeSetting = 999
        compare(metrics.launcherFont.pointSize, 32)
        metrics.railWidthSetting = 1; metrics.railIconSetting = 64
        verify(metrics.railWidth >= 76)
        metrics.railGapSetting = 999
        compare(metrics.railGap, 24)
        metrics.railGapSetting = 0; metrics.railWidthSetting = 0; metrics.railIconSetting = 0
        metrics.fontSizeSetting = 0; metrics.fontFamilySetting = ""
    }
    function test_independentSizes() {
        compare(metrics.railIconSize, Kirigami.Units.iconSizes.smallMedium)
        compare(metrics.appIconSize, Kirigami.Units.iconSizes.medium)
        compare(metrics.searchIconSize, Kirigami.Units.iconSizes.medium)
        metrics.railIconSetting = 48
        metrics.appIconSetting = 20
        metrics.searchIconSetting = 64
        compare(metrics.railIconSize, 48)
        compare(metrics.appIconSize, 20)
        compare(metrics.searchIconSize, 64)
        verify(metrics.railWidth >= 60)
        metrics.railIconSetting = 0; metrics.appIconSetting = 0; metrics.searchIconSetting = 0
    }
}
