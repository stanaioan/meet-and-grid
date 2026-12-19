#!/usr/bin/env python3
"""Copies the screenshots attached to a UI-test result bundle into UITests/Screenshots (git-ignored).

The UI-test runner is sandboxed and cannot write into the repository, so the tests attach screenshots to the
result and this script exports them: UITests/Screenshots/<TestClass>.<testName>-<screenshot name>.png
"""
import json, os, re, shutil, subprocess, sys, tempfile

def main(result):
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "Screenshots")
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".png"):
            os.remove(os.path.join(out, f))
    tmp = tempfile.mkdtemp(prefix="joiner-xcresult-")
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", result, "--output-path", tmp],
                   check=True, stdout=subprocess.DEVNULL)
    count = 0
    for test in json.load(open(os.path.join(tmp, "manifest.json"))):
        test_id = re.sub(r"[^A-Za-z0-9.]+", "_", (test.get("testIdentifier") or test.get("testIdentifierName") or "test").replace("()", "").replace("/", "."))
        for a in test.get("attachments", []):
            file = a.get("exportedFileName", "")
            name = a.get("suggestedHumanReadableName", "")
            if not file.endswith(".png"):        # screenshots only: skip screen recordings and synthesized events
                continue
            label = re.sub(r"_\d+_[0-9A-Fa-f-]{36}(\.png)?$", "", name)       # "4-grid_0_UUID.png" -> "4-grid"
            shutil.copy(os.path.join(tmp, file), os.path.join(out, f"{test_id}-{label}.png"))
            count += 1
    shutil.rmtree(tmp, ignore_errors=True)
    print(f"exported {count} screenshot(s) to {out}")

if __name__ == "__main__":
    main(sys.argv[1])
