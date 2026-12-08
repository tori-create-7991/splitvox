#!/bin/bash
# Integration check: render the packaged settings with isolated preferences.
set -euo pipefail
cd "$(dirname "$0")/.."

python3 - "${1:-$PWD/Splitvox.app}" <<'PY'
import pathlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
import uuid

source = pathlib.Path(sys.argv[1]).resolve(strict=True)
subprocess.run(["codesign", "--verify", "--strict", str(source)], check=True)
with (source / "Contents/Info.plist").open("rb") as file:
    info = plistlib.load(file)
domain = info["CFBundleIdentifier"]

def preferences():
    result = subprocess.run(
        ["defaults", "export", domain, "-"], stdin=subprocess.DEVNULL,
        capture_output=True, timeout=10,
    )
    if result.returncode == 0:
        return plistlib.loads(result.stdout)
    domains = subprocess.run(
        ["defaults", "domains"], stdin=subprocess.DEVNULL,
        capture_output=True, text=True, timeout=10, check=True,
    )
    if domain in [item.strip() for item in domains.stdout.split(",")]:
        sys.exit("FAIL: could not read existing application preferences")
    return None

original_preferences = preferences()
with tempfile.TemporaryDirectory(prefix="splitvox-settings-") as directory:
    app = pathlib.Path(directory) / "Splitvox.app"
    shutil.copytree(source, app, symlinks=True)
    # A separate bundle identifier isolates UserDefaults, shortcut initialization,
    # and login-item status from the normally installed application.
    probe_domain = domain + ".settings-probe." + uuid.uuid4().hex
    info["CFBundleIdentifier"] = probe_domain
    with (app / "Contents/Info.plist").open("wb") as file:
        plistlib.dump(info, file)
    subprocess.run(["codesign", "--force", "--sign", "-", str(app)], check=True)

    def probe():
        return subprocess.run(
            [str(app / "Contents/MacOS/Splitvox"), "--probe-settings"],
            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30,
        )

    try:
        result = probe()
        if result.returncode != 0 or "settings_view=ok" not in result.stdout:
            sys.exit(f"FAIL: relocated settings probe exited {result.returncode}\n{result.stderr}")
        subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
        print("PASS: relocated app renders settings", flush=True)

        # Build products stay in place. If the binary falls back to them, this
        # negative control would incorrectly succeed and fail the check.
        resource = app / "Contents/Resources/KeyboardShortcuts_KeyboardShortcuts.bundle"
        resource.rename(app.parent / "removed-resource.bundle")
        result = probe()
        if result.returncode == 0:
            sys.exit("FAIL: settings probe did not detect missing packaged resources")
        if "unable to find bundle named KeyboardShortcuts_KeyboardShortcuts" not in result.stderr:
            sys.exit(f"FAIL: unexpected probe failure {result.returncode}\n{result.stderr}")
        print("PASS: missing resource is detected without a build-directory fallback")
    finally:
        subprocess.run(
            ["defaults", "delete", probe_domain], stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10,
        )
        if preferences() != original_preferences:
            sys.exit("FAIL: application preferences changed during the settings probe")
PY
