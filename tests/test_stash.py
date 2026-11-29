from pathlib import Path
import json
import io
import os
import re
import subprocess
import tempfile
import tarfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class StashIntegrationTests(unittest.TestCase):
    def test_launcher_preserves_paths_with_spaces(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            kitty = directory / "ghostty"
            kitty.write_text("#!/usr/bin/env python3\nimport json, os, sys\nfrom pathlib import Path\nPath(os.environ['STASH_TEST_ARGUMENTS']).write_text(json.dumps(sys.argv[1:]))\n")
            kitty.chmod(0o755)
            output = directory / "arguments.json"
            track = "/music/Artist Name/Album Name/01 Song.flac"
            environment = {**os.environ, "PATH": f"{directory}:{os.environ['PATH']}",
                           "STASH_BINARY": "/usr/bin/true", "STASH_TEST_ARGUMENTS": str(output)}
            subprocess.run(["bash", str(ROOT / "scripts/stash-open"), track], env=environment, check=True)
            self.assertEqual(json.loads(output.read_text()), ["--class=com.spectrumos.stash", "-e", "/usr/bin/true", track])

    def test_launcher_reuses_the_existing_stash_player(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            binary = root / "stash"
            binary.write_text("#!/bin/sh\nexit 0\n")
            binary.chmod(0o755)
            launcher = root / "stash-open"
            launcher.write_text((ROOT / "scripts/stash-open").read_text().replace("/usr/bin/stash", str(binary)))
            for name, body in (
                ("playerctl", "exit 0"),
                ("hyprctl", 'if [ "$1" = "-j" ]; then printf \'[{"class":"com.spectrumos.stash"}]\'; else printf "%s\\n" "$@" > "$STASH_TEST_FOCUS"; fi'),
                ("ghostty", 'touch "$STASH_TEST_DUPLICATE"'),
            ):
                command = root / name
                command.write_text("#!/bin/sh\n" + body + "\n")
                command.chmod(0o755)
            env = {**os.environ, "PATH": str(root) + ":" + os.environ["PATH"],
                   "STASH_TEST_FOCUS": str(root / "focus"),
                   "STASH_TEST_DUPLICATE": str(root / "duplicate")}
            env.pop("STASH_BINARY", None)
            subprocess.run(["bash", str(launcher)], env=env, check=True)
            self.assertIn("com.spectrumos.stash", (root / "focus").read_text())
            self.assertFalse((root / "duplicate").exists())

    def test_launcher_opens_a_frontend_for_a_background_engine(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            binary = root / "stash"
            binary.write_text("#!/bin/sh\nexit 0\n")
            binary.chmod(0o755)
            launcher = root / "stash-open"
            launcher.write_text((ROOT / "scripts/stash-open").read_text().replace("/usr/bin/stash", str(binary)))
            for name, body in (
                ("playerctl", "exit 0"),
                ("hyprctl", "printf '[]'"),
                ("ghostty", 'printf "%s\\n" "$@" > "$STASH_TEST_ARGUMENTS"'),
            ):
                command = root / name
                command.write_text("#!/bin/sh\n" + body + "\n")
                command.chmod(0o755)
            env = {**os.environ, "PATH": str(root) + ":" + os.environ["PATH"],
                   "STASH_TEST_ARGUMENTS": str(root / "arguments")}
            env.pop("STASH_BINARY", None)
            subprocess.run(["bash", str(launcher)], env=env, check=True)
            self.assertEqual((root / "arguments").read_text().splitlines(),
                ["--class=com.spectrumos.stash", "-e", str(binary), "--client"])

    def test_missing_binary_fails_before_starting_terminal(self):
        result = subprocess.run(["bash", str(ROOT / "scripts/stash-open")],
                                env={**os.environ, "STASH_BINARY": "/nonexistent/stash"},
                                text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Install or update spectrum-desktop", result.stderr)

    def test_launcher_entry_is_valid(self):
        subprocess.run(["desktop-file-validate", str(ROOT / "integrations/stash/stash.desktop")], check=True)

    def test_desktop_package_does_not_restore_the_obsolete_stash_release(self):
        recipe_path = ROOT / "packages/spectrum-desktop/PKGBUILD"
        if not recipe_path.exists():
            recipe_path = Path("/startdir/PKGBUILD")
        recipe = recipe_path.read_text()
        version = re.search(r"^_stash_version=(\d+\.\d+\.\d+)$", recipe, re.MULTILINE).group(1)
        self.assertGreaterEqual(tuple(map(int, version.split("."))), (1, 0, 0))
        if version == "1.0.0":
            self.assertIn("986d0ad332d75df50d44cf6df5ee75eafe1b15cb4765f1e0c3f8b191f8ab05fc", recipe)
        metadata_path = recipe_path.with_name(".SRCINFO")
        if metadata_path.exists():
            metadata = metadata_path.read_text()
            self.assertIn(f"stash-{version}-linux-x86_64::https://github.com/gibranlp/stash/releases/download/v{version}/stash-linux-x86_64", metadata)

    def test_iso_target_gets_stash_from_signed_desktop_package(self):
        recipe_path = ROOT / "packages/spectrum-desktop/PKGBUILD"
        if not recipe_path.exists():
            recipe_path = Path("/startdir/PKGBUILD")
        recipe = recipe_path.read_text()
        backend = (ROOT / "installer/spectrum-installer-backend").read_text()
        self.assertIn('"$srcdir/stash-$_stash_version-linux-x86_64" "$pkgdir/usr/bin/stash"', recipe)
        self.assertIn('"$srcdir/questline-$_questline_version-linux-x86_64" "$pkgdir/usr/bin/questline"', recipe)
        self.assertIn('pacman -Syu --needed --noconfirm spectrum-desktop', backend)
        self.assertIn('run arch-chroot "$target" test -x /usr/bin/stash', backend)
        self.assertIn('run arch-chroot "$target" /usr/bin/questline --version', backend)
        self.assertIn('bash "$project_root/scripts/check-bundled-apps" "$repository"',
                      (ROOT / "scripts/build-iso").read_text())
        self.assertIn('SigLevel = Required DatabaseRequired TrustedOnly', backend)
        self.assertNotIn('cargo', backend)

    def test_iso_preflight_checks_indexed_package_for_both_apps(self):
        required = ("usr/bin/stash", "usr/bin/questline", "usr/lib/spectrumos/stash-open",
                    "usr/lib/spectrumos/questline-open", "usr/share/applications/stash.desktop",
                    "usr/lib/spectrumos/magnet-open", "usr/lib/spectrumos/magnet-adapter",
                    "usr/share/applications/magnet.desktop",
                    "usr/share/spectrumos/spectrum-shell/MagnetDownloads.qml")
        with tempfile.TemporaryDirectory() as temporary:
            repository = Path(temporary)
            filename = "spectrum-desktop-0.1.0-162-x86_64.pkg.tar.zst"
            with tarfile.open(repository / "spectrumos.db.tar.zst", "w") as archive:
                payload = f"%NAME%\nspectrum-desktop\n\n%FILENAME%\n{filename}\n\n%DEPENDS%\nspectrum-magnet>=0.1.0\n".encode()
                entry = tarfile.TarInfo("spectrum-desktop-0.1.0-162/desc")
                entry.size = len(payload)
                archive.addfile(entry, io.BytesIO(payload))
                payload = b"%NAME%\nspectrum-magnet\n\n%FILENAME%\nspectrum-magnet-0.1.0-1-x86_64.pkg.tar.zst\n"
                entry = tarfile.TarInfo("spectrum-magnet-0.1.0-1/desc")
                entry.size = len(payload)
                archive.addfile(entry, io.BytesIO(payload))
            with tarfile.open(repository / "spectrum-magnet-0.1.0-1-x86_64.pkg.tar.zst", "w") as archive:
                for name in ("usr/bin/magnet", "usr/share/licenses/spectrum-magnet/LICENSE"):
                    archive.addfile(tarfile.TarInfo(name))
            for missing in (None, *required):
                with self.subTest(missing=missing):
                    with tarfile.open(repository / filename, "w") as archive:
                        for name in required:
                            if name != missing:
                                archive.addfile(tarfile.TarInfo(name))
                    result = subprocess.run(["bash", str(ROOT / "scripts/check-bundled-apps"), str(repository)],
                                            capture_output=True, text=True)
                    self.assertEqual(result.returncode, 0 if missing is None else 1, result.stderr)
                    if missing:
                        self.assertIn(missing, result.stderr)
            (repository / filename).unlink()
            result = subprocess.run(["bash", str(ROOT / "scripts/check-bundled-apps"), str(repository)],
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn("indexed spectrum-desktop artifact", result.stderr)
