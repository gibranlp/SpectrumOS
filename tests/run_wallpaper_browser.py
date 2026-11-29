#!/usr/bin/env python3
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="spectrum-wallpaper-browser-") as temporary:
    directory = Path(temporary)
    shutil.copytree(root / "configs/spectrum-shell", directory / "shell")
    browser = directory / "shell/WallpaperBrowser.qml"
    source = browser.read_text().replace("PanelWindow {", "FloatingWindow {", 1)
    for line in ['    anchors { top: true; bottom: true; left: true; right: true }\n',
                 '    exclusionMode: ExclusionMode.Ignore\n',
                 '    WlrLayershell.layer: WlrLayer.Top\n',
                 '    WlrLayershell.namespace: "spectrum-widget-wallpaperbrowser"\n',
                 '    WlrLayershell.keyboardFocus: panelFocus.mode\n']:
        source = source.replace(line, "", 1)
    browser.write_text(source)
    image = directory / "wallpaper.svg"
    image.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="230" height="140"><rect width="230" height="140" fill="#35728d"/></svg>')
    test = directory / "WallpaperBrowserTests.qml"
    test.write_text((root / "tests/qml/WallpaperBrowserTests.qml").read_text().replace('"../../configs/spectrum-shell"', '"shell"'))
    environment = dict(os.environ, XDG_RUNTIME_DIR=str(directory), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", SPECTRUM_WALLPAPER_TEST_IMAGE=str(image))
    result = subprocess.run(["qs", "--path", str(test), "--no-color"], env=environment, capture_output=True, text=True, timeout=20)
    output = result.stdout + result.stderr
    print(output, end="")
    if result.returncode or not re.search(r"Wallpaper browser: \d+ passed 0 failed", output):
        raise SystemExit(1)
