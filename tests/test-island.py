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

    def test_installed_stock_transform_if_present(self):
        if not os.environ.get("NITOREL_TEST_STOCK"):
            self.skipTest("Optional stock source test: set NITOREL_TEST_STOCK")
        path=Path(os.environ["NITOREL_TEST_STOCK"])
        if not path.is_file():
            self.skipTest("Installed stock bar not available")
        original=path.read_text()
        rendered=island.transform(original)
        self.assertIn("id: locusIslandInput",rendered)
        self.assertIn("locusLeftPlate",rendered)
        self.assertIn("locusCenterPlate",rendered)
        self.assertIn("locusRightPlate",rendered)
        self.assertIn("property real locusExtent",rendered)
        self.assertIn('Util.execDetached("omarchy-shell shell rescanPlugins")',rendered)
        # The islands keep the height the user chose for the bar.
        size=lambda text:[l for l in text.splitlines() if "readonly property int barSize:" in l]
        self.assertEqual(size(rendered),size(original))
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
