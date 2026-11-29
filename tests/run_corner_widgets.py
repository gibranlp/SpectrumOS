#!/usr/bin/env python3
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="spectrum-corner-widgets-") as temporary:
    directory = Path(temporary)
    shutil.copytree(root / "configs/spectrum-shell", directory / "shell")
    for name in ["ControlCenter", "NotificationCenter", "AppStorePanel", "FavoritesPanel", "ScreenshotPanel", "PickerPanel"]:
        panel = directory / "shell" / (name + ".qml")
        source = panel.read_text().replace("PanelWindow {", "FloatingWindow {\n    implicitWidth: 800\n    implicitHeight: 600", 1)
        source = re.sub(r'^    (?:anchors \{.*\}|WlrLayershell\..*|exclusionMode:.*|focusable:.*)\n', '', source, flags=re.M)
        panel.write_text(source)
    source = (root / "tests/qml/CornerWidgetsTests.qml").read_text().replace('"../../configs/spectrum-shell"', '"shell"')
    (directory / "Test.qml").write_text(source)
    runtime = directory / "runtime"
    runtime.mkdir(mode=0o700)
    result = subprocess.run(["qs", "--path", str(directory / "Test.qml"), "--no-color"],
                            env=dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", XDG_RUNTIME_DIR=str(runtime)),
                            capture_output=True, text=True, timeout=25)
    output = result.stdout + result.stderr
    print(output, end="")
    if result.returncode or not re.search(r"Corner widgets: \d+ passed 0 failed", output):
        raise SystemExit(1)
