import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="spectrum-gaming-tray-") as temporary:
    folder = Path(temporary)
    shutil.copytree(root / "configs/spectrum-shell", folder / "ui")
    panel = folder / "ui/GamingTray.qml"
    source = panel.read_text().replace("PanelWindow {", "FloatingWindow {")
    source = re.sub(r'^\s*(?:anchors \{ top: true; right: true \}|margins\.(?:top|right):.*|exclusionMode:.*|WlrLayershell\..*|focusable:.*)\n', '', source, flags=re.M)
    panel.write_text(source)
    test = (root / "tests/qml/GamingTrayTests.qml").read_text().replace("../../configs/spectrum-shell", "ui")
    (folder / "shell.qml").write_text(test)
    runtime = folder / "runtime"
    runtime.mkdir(mode=0o700)
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", XDG_RUNTIME_DIR=str(runtime))
    result = subprocess.run(["qs", "--path", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=25)
    output = result.stdout + result.stderr
    print(output)
    if result.returncode or not re.search(r"Gaming tray: \d+ passed 0 failed", output):
        raise SystemExit(1)
