from pathlib import Path
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'tests/qml/tst_BarExtras.qml').read_text()
source = source.replace('import "../../configs/spectrum-shell" as Shell',
                        f'import Quickshell\nimport "{(ROOT / "configs/spectrum-shell").as_uri()}" as Shell')
source = source.replace('TestCase {', 'FloatingWindow {\n    visible: true\n    implicitWidth: 440\n    implicitHeight: 1400\nTestCase {', 1) + '\n}\n'
source = source.replace('    when: windowShown', '    when: true\n    onCompletedChanged: if (completed) { console.log("BAR_EXTRAS_TESTS", qtest_results.passCount, qtest_results.failCount); Qt.quit(); }')
with tempfile.TemporaryDirectory(prefix='spectrum-bar-extras-') as directory:
    path = Path(directory) / 'shell.qml'
    path.write_text(source)
    result = subprocess.run(['qs', '-p', str(path), '--no-color'], capture_output=True, text=True, timeout=30,
                            env={**os.environ, 'QT_QPA_PLATFORM': 'offscreen', 'QT_QUICK_BACKEND': 'software', 'XDG_RUNTIME_DIR': directory})
    output = result.stdout + result.stderr
    print(output)
    if result.returncode or not re.search(r'BAR_EXTRAS_TESTS \d+ 0\b', output):
        raise SystemExit(1)
