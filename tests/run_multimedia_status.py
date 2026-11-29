#!/usr/bin/env python3
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="sp-status-") as temporary:
    directory = Path(temporary)
    shutil.copytree(root / "configs/spectrum-shell", directory / "shell")
    source = (root / "configs/spectrum-shell/shell.qml").read_text()
    start = source.index('            PanelWindow {\n                id: focusCorner')
    end = source.index('            property bool calculatorKeyboardActive', start)
    corner = source[start:end].replace('PanelWindow {', 'FloatingWindow {', 1)
    corner = re.sub(r'^\s*(?:anchors \{ top: true; left:.*|exclusionMode:.*|WlrLayershell\..*|focusable:.*)\n', '', corner, flags=re.M)
    harness = (root / "tests/qml/MultimediaStatusTests.qml").read_text()
    (directory / "Test.qml").write_text(harness.replace('"../../configs/spectrum-shell"', '"shell"').replace('    STATUS_CORNER', corner))
    runtime = directory / "runtime"
    runtime.mkdir(mode=0o700)
    result = subprocess.run(['qs', '-p', str(directory / 'Test.qml'), '--no-color'],
                            env=dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software', XDG_RUNTIME_DIR=str(runtime)),
                            capture_output=True, text=True, timeout=25)
    output = result.stdout + result.stderr
    print(output, end='')
    if result.returncode or not re.search(r'Multimedia status: \d+ passed 0 failed', output):
        raise SystemExit(1)
