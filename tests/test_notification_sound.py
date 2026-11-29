import os
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
sound = runpy.run_path(str(ROOT / "scripts/notification-sound"))


class NotificationSoundTests(unittest.TestCase):
    def test_both_events_use_the_supplied_assets(self):
        with tempfile.TemporaryDirectory() as runtime:
            with patch.dict(os.environ, {"XDG_RUNTIME_DIR": runtime}), patch("subprocess.run") as play:
                for event, filename in sound["SOUNDS"].items():
                    sound["play"](event)
                    command = play.call_args.args[0]
                    self.assertEqual(command[-1], "/usr/share/spectrumos/sounds/" + filename)
                    self.assertEqual(command[0], "ffplay")
                    self.assertFalse(play.call_args.kwargs["check"])
                    self.assertTrue((ROOT / "Sounds" / filename).is_file())

    def test_overlapping_event_is_skipped(self):
        with tempfile.TemporaryDirectory() as runtime:
            with patch.dict(os.environ, {"XDG_RUNTIME_DIR": runtime}), patch("subprocess.run") as play:
                with patch("fcntl.flock", side_effect=BlockingIOError):
                    sound["play"]("notification")
                play.assert_not_called()

    def test_missing_runtime_is_silent(self):
        with patch.dict(os.environ, {"XDG_RUNTIME_DIR": ""}), patch("subprocess.run") as play:
            sound["play"]("timer")
            play.assert_not_called()
