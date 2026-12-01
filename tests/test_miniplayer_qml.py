"""Runs the QML tests in tests/qml when Qt's qmltestrunner is installed."""
import os
from pathlib import Path
import shutil
import subprocess
import unittest

HERE = Path(__file__).resolve().parent / "qml"
RUNNER = shutil.which("qmltestrunner6") or shutil.which("qmltestrunner") or (
  "/usr/lib/qt6/bin/qmltestrunner" if Path("/usr/lib/qt6/bin/qmltestrunner").exists() else None)


@unittest.skipUnless(RUNNER, "qmltestrunner is not installed")
class QmlTests(unittest.TestCase):
  def test_qml(self):
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen")
    result = subprocess.run(
      [RUNNER, "-import", str(HERE / "stubs"), "-input", str(HERE)],
      env=env, capture_output=True, text=True, timeout=120)
    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
  unittest.main()
