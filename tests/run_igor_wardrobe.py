#!/usr/bin/env python3
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description="Load the wardrobe against packaged Igor runtimes.")
parser.add_argument("packages", nargs="+", type=Path)
args = parser.parse_args()
for package in args.packages:
    with tempfile.TemporaryDirectory(prefix="igor-wardrobe-") as temporary:
        directory = Path(temporary)
        subprocess.run(["bsdtar", "-xf", str(package.resolve()), "-C", str(directory)], check=True)
        catalog = json.loads((directory / "usr/share/igor/catalog.json").read_text())["outfits"]
        assert all(row["access"] == "free" for row in catalog)
        source = """import QtQuick
import Quickshell
import Spectrum.Igor.Desktop 1.0 as Desktop
Scope {
    Desktop.WardrobeState { id: store }
    QtObject {
        id: theme
        property var igorWardrobe: store
        property var colors: ({background:"#111111",surface:"#222222",surface_alt:"#333333",foreground:"white",muted:"gray",accent:"cyan",accent_alt:"green"})
        property string fontFamily: "sans-serif"
        property int fontSize: 13
        property bool animationsEnabled: false
    }
    Loader {
        id: loader
        Component.onCompleted: setSource(MODULE_URL, {theme:theme, active:true})
    }
    Timer {
        interval: 1500; running: true
        onTriggered: {
            if (loader.status !== Loader.Ready || !loader.item) Qt.exit(1);
            for (const child of loader.item.children) {
                if (typeof child.account !== "undefined" && child.visible) Qt.exit(2);
            }
            if (typeof loader.item.accountControlsVisible !== "undefined" && loader.item.accountControlsVisible) Qt.exit(3);
            console.log("Wardrobe package compatibility: passed");
            Qt.quit();
        }
    }
}
""".replace("MODULE_URL", json.dumps((ROOT / "configs/spectrum-shell/IgorWardrobeModule.qml").as_uri()))
        (directory / "test.qml").write_text(source)
        result = subprocess.run(["qs", "--path", str(directory / "test.qml"), "--no-color"],
            env={**os.environ, "QT_QPA_PLATFORM":"offscreen", "QT_QUICK_BACKEND":"software",
                 "QML_IMPORT_PATH":str(directory / "usr/lib/qt6/qml"),
                 "XDG_CONFIG_HOME":str(directory / "config")}, capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        if result.returncode or "Wardrobe package compatibility: passed" not in output or "Cannot assign" in output:
            raise SystemExit(output)
        print(f"{package.name}: passed; {len(catalog)} packaged free outfits")
