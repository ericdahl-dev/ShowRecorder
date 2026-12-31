#!/usr/bin/env python3
"""The macOS app's entitlements (#1471). In the App Sandbox the Find Mixers scan's UDP socket got EPERM on every
recvfrom, so a Mac found no mixer: receiving needs com.apple.security.network.server next to network.client.
App/ShowRecorder.entitlements is what xcodegen writes from project.yml, so both must agree. Plain files, no build, runs anywhere.
Run: python3 scripts/test_entitlements.py"""
import os, plistlib, re, sys, unittest

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked; running the tests mustn't change it

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def entitlements_file():
    with open(os.path.join(ROOT, "App", "ShowRecorder.entitlements"), "rb") as f:
        return plistlib.load(f)


def project_yml_entitlements():
    """The `entitlements: properties:` block of the app target in project.yml, as {key: bool}."""
    with open(os.path.join(ROOT, "project.yml")) as f:
        lines = f.read().splitlines()
    start = next(i for i, l in enumerate(lines) if l.strip() == "path: App/ShowRecorder.entitlements")
    props = {}
    for l in lines[start + 2:]:
        if l.strip().startswith("#"):
            continue
        m = re.match(r"^\s{8}(com\.apple\.[\w.\-]+):\s*(true|false)\s*$", l)
        if not m:
            break
        props[m.group(1)] = m.group(2) == "true"
    return props


class MacEntitlements(unittest.TestCase):
    def test_entitlements_file_can_receive_and_send(self):
        e = entitlements_file()
        self.assertIs(e.get("com.apple.security.network.server"), True)
        self.assertIs(e.get("com.apple.security.network.client"), True)

    def test_project_yml_can_receive_and_send(self):
        p = project_yml_entitlements()
        self.assertIs(p.get("com.apple.security.network.server"), True)
        self.assertIs(p.get("com.apple.security.network.client"), True)

    def test_project_yml_matches_the_entitlements_file(self):
        self.assertEqual(project_yml_entitlements(), entitlements_file())

    def test_sandbox_stays_on(self):
        self.assertIs(entitlements_file().get("com.apple.security.app-sandbox"), True)


if __name__ == "__main__":
    unittest.main()
