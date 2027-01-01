#!/usr/bin/env python3
"""Safe tests: no running shell is contacted, no real user config is changed."""
import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader("island", str(ROOT/"bridge/locus-island"))
spec = importlib.util.spec_from_loader(loader.name, loader)
island = importlib.util.module_from_spec(spec)
loader.exec_module(island)

# The lines of the stock bar that the island adapts, in the wording of each
# supported Omarchy release. Full files: see NITOREL_TEST_STOCK below.
STOCK_BAR = """Item {
  property color barForeground: useTransparentForeground ? Util.mix(transparentForeground, themeForeground, consoleBlend) : themeForeground
  onBarConfigChanged: applyBarConfig()

  PanelWindow {
    visible: @MIST@root.requestedTransparent && !root.barHidden
  }

  component BarPanel: PanelWindow {
    id: barWindow
    margins {
      bottom: root.barHidden && barWindow.surfaceEdge === "bottom" ? -barWindow.surfaceThickness : 0
    }
    mask: underFullscreen && !dragActive ? noInputRegion : null

    Item {
@STRIP@        anchors.fill: parent
        color: root.transparent ? "transparent" : (root.glassy ? root.glassBackground : root.background)
@EDGE@      }

      Rectangle {
        visible: opacity > 0 && (root.transparent || root.glassy)
      }

      Loader {
        anchors.fill: parent
        sourceComponent: root.vertical ? verticalBar : horizontalBar
      }
    }

    Component {
      id: horizontalBar

      Item {
        WidgetPool { id: horizontalPool }

        CenterModules {
          anchors.fill: parent
        }

        LeftModules {
@LEFT@          window: barWindow
          pool: horizontalPool
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }

        RightModules {
          id: rightModules
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }

  component DragGhostPanel: PanelWindow {}

  component CenterModules: Item {
    id: centerRoot

    property var window: null

    CenterSections {
      anchors.fill: parent
      window: centerRoot.window
    }
  }

  component CenterSections: Item {
    id: sections

    property var window: null
  }
}
"""
WORDING = {
    "4.6": {"MIST": "", "STRIP": "      Rectangle {\n", "EDGE": "", "LEFT": ""},
    "4.7": {
        "MIST": "!reanchoring && ",
        "STRIP": "      BorderSurface {\n"
                 "        readonly property bool solid: !root.transparent && !root.glassy\n\n",
        "EDGE": '        borderSpec: solid ? Border.surfaceSpec("bar", "border", root.background, 0) : Border.none()\n'
                '        texture: solid ? Border.texture("bar") : null\n',
        "LEFT": "          id: leftModules\n",
    },
}

def stock_bar(**wording):
    text = STOCK_BAR
    for key, value in wording.items():
        text = text.replace("@" + key + "@", value)
    return text

class IslandTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        config = self.root/"config"
        plugin = config/"plugins"/island.ID
        config.mkdir()
        self.config = config/"shell.json"
        self.config.write_text(json.dumps({"version":1,"idle":{"lock":123},"bar":{
            "id":"example.backup","position":"bottom","layout":{"left":[{"id":"widget.a","x":1}],
            "center":[{"id":"widget.b"}]}}}))
        self.patch = patch.multiple(island,CONFIG=config,PLUGIN=plugin,STATE=self.root/"state",
                    STOCK=self.root/"stock",HOST=self.root/"host",SHELL=self.root/"host/shell")
        self.patch.start()
        self.addCleanup(self.patch.stop)

    def fake_ipc(self,*args):
        if args[0]=="enablePlugin":
            config=json.loads(self.config.read_text())
            config["bar"]["id"]=args[1]
            self.config.write_text(json.dumps(config))
            return "ok"
        return ""

    def test_apply_restore_preserves_layout(self):
        original=json.loads(self.config.read_text())
        with patch.object(island,"prepare"),patch.object(island,"ipc",side_effect=self.fake_ipc):
            island.apply()
            self.assertEqual(island.selected(),island.ID)
            self.assertEqual(json.loads(self.config.read_text())["bar"]["layout"],original["bar"]["layout"])
            island.restore()
            self.assertEqual(json.loads(self.config.read_text()),original)

    def test_apply_failure_rolls_back(self):
        def failure(*args):
            if args==("enablePlugin",island.ID,"{}"):
                self.fake_ipc(*args)
                return "load failed"
            return self.fake_ipc(*args)
        with patch.object(island,"prepare"),patch.object(island,"ipc",side_effect=failure):
            with self.assertRaises(ValueError): island.apply()
            self.assertEqual(island.selected(),"example.backup")

    def test_rejects_unknown_revision_without_writes(self):
        island.STOCK.mkdir()
        (island.STOCK/"Bar.qml").write_text("Item {}")
        (island.STOCK/"BarModel.js").write_text("")
        with self.assertRaises(ValueError): island.prepare()
        self.assertFalse(island.PLUGIN.exists())

    def test_nonbottom_does_not_change_selection(self):
        config=json.loads(self.config.read_text())
        config["bar"]["position"]="top"
        self.config.write_text(json.dumps(config))
        with patch.object(island,"ipc") as ipc:
            with self.assertRaises(ValueError): island.apply()
            ipc.assert_not_called()

    def assert_island(self, original):
        rendered=island.transform(original)
        self.assertIn("id: locusIslandInput",rendered)
        self.assertIn("locusLeftPlate",rendered)
        self.assertIn("locusCenterPlate",rendered)
        self.assertIn("locusRightPlate",rendered)
        self.assertIn("property real locusExtent",rendered)
        self.assertIn('Util.execDetached("omarchy-shell shell rescanPlugins")',rendered)
        # The left plate measures the left section, which has to carry that ID once.
        self.assertIn("leftModules.width + 24",rendered)
        self.assertEqual(rendered.count("id: leftModules\n"),1)
        # No full-width border or texture behind the islands.
        self.assertEqual("property bool solid: !barWindow.locusIsland &&" in rendered,
                         "readonly property bool solid:" in original)
        # The islands keep the height the user chose for the bar.
        size=lambda text:[l for l in text.splitlines() if "readonly property int barSize:" in l]
        self.assertEqual(size(rendered),size(original))

    def test_adapts_each_supported_release(self):
        for release, wording in WORDING.items():
            with self.subTest(release=release):
                self.assert_island(stock_bar(**wording))

    def test_rejects_unknown_wording(self):
        for release, wording in WORDING.items():
            for key, unknown in (("MIST","!other && "),("STRIP","      Other {\n"),
                                 ("LEFT","          id: other\n")):
                with self.subTest(release=release, key=key):
                    with self.assertRaises(ValueError):
                        island.transform(stock_bar(**dict(wording, **{key: unknown})))

    def test_installed_stock_transform_if_present(self):
        # One or more stock Bar.qml files, separated by colons.
        paths=[Path(p) for p in os.environ.get("NITOREL_TEST_STOCK","").split(os.pathsep) if p]
        if not paths:
            self.skipTest("Optional stock source test: set NITOREL_TEST_STOCK")
        for path in paths:
            with self.subTest(path=str(path)):
                original=path.read_text()
                self.assert_island(original)
                self.assertEqual(path.read_text(),original)

    def test_slider_contract(self):
        panel=(ROOT/"shell/com.nitorel.locus/SettingsPanel.qml").read_text()
        self.assertIn("interactive: !panel.sliderDragging",panel)
        self.assertIn('activeTab === "launcher"',panel)
        self.assertIn("panel.theme.setWindowSize",panel)
        self.assertIn("LocusThemePreview",panel)
        self.assertIn("locus-island",panel)
        menu=(ROOT/"shell/com.nitorel.locus/Menu.qml").read_text()
        theme=(ROOT/"shell/com.nitorel.locus/LocusTheme.qml").read_text()
        self.assertIn("Math.min(locusTheme.launcherWidth, parent.width - 32)",menu)
        self.assertIn("Math.min(locusTheme.launcherHeight, parent.height - 32)",menu)
        self.assertIn("function setWindowSize(w, h)",theme)

if __name__ == "__main__":
    unittest.main()
