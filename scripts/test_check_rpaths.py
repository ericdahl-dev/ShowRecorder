#!/usr/bin/env python3
"""Tests for check_rpaths.py: a Mac app whose only rpath is the iOS `@executable_path/Frameworks` can't find its
frameworks (#1354). Feeds otool's text and a temporary .app layout, so it runs anywhere, with no otool.
Run: python3 scripts/test_check_rpaths.py"""
import os, sys, tempfile, unittest

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked; running the tests mustn't change it

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_rpaths as cr


def otool_l(*rpaths):
    return "Mach-O 64-bit executable arm64\nLoad command 14\n          cmd LC_LOAD_DYLIB\n         name /usr/lib/libSystem.B.dylib (offset 24)\n" + "".join(
        "Load command %d\n          cmd LC_RPATH\n      cmdsize 48\n         path %s (offset 12)\n" % (20 + i, p)
        for i, p in enumerate(rpaths))


OTOOL_DEPS = "ShowRecorder:\n\t/usr/lib/libSystem.B.dylib (compatibility version 1.0.0)\n\t@rpath/Sentry.framework/Versions/A/Sentry (compatibility version 1.0.0)\n"


def make_app(root, rpaths):
    """A fake Mac .app with Sentry in Contents/Frameworks; returns (app, the checker's `binaries`)."""
    app = os.path.join(root, "ShowRecorder.app")
    sentry = os.path.join(app, "Contents", "Frameworks", "Sentry.framework", "Versions", "A")
    os.makedirs(sentry)
    os.makedirs(os.path.join(app, "Contents", "MacOS"))
    open(os.path.join(sentry, "Sentry"), "w").close()
    main = os.path.join(app, "Contents", "MacOS", "ShowRecorder")
    return app, [(main, [], cr.parse_rpath_dependencies(OTOOL_DEPS))]


class ParseTests(unittest.TestCase):
    def test_reads_every_rpath(self):
        self.assertEqual(cr.parse_rpaths(otool_l("@executable_path/../Frameworks", "@loader_path/Frameworks")),
                         ["@executable_path/../Frameworks", "@loader_path/Frameworks"])

    def test_ignores_other_commands_path_lines(self):
        self.assertEqual(cr.parse_rpaths("          cmd LC_LOAD_DYLIB\n         path /nope (offset 1)\n"), [])

    def test_reads_only_rpath_dependencies(self):
        self.assertEqual(cr.parse_rpath_dependencies(OTOOL_DEPS), ["@rpath/Sentry.framework/Versions/A/Sentry"])


class ResolveTests(unittest.TestCase):
    def test_ios_layout_rpath_fails_a_mac_app(self):
        with tempfile.TemporaryDirectory() as root:
            app, binaries = make_app(root, None)
            found = cr.problems(app, ["@executable_path/Frameworks"], binaries)
            self.assertEqual(len(found), 2, found)
            self.assertIn("Sentry.framework/Versions/A/Sentry", found[0])
            self.assertIn("@executable_path/../Frameworks", found[1])

    def test_mac_layout_rpath_passes(self):
        with tempfile.TemporaryDirectory() as root:
            app, binaries = make_app(root, None)
            self.assertEqual(cr.problems(app, ["@executable_path/Frameworks", "@executable_path/../Frameworks"], binaries), [])

    def test_no_rpath_at_all_fails(self):
        with tempfile.TemporaryDirectory() as root:
            app, binaries = make_app(root, None)
            self.assertNotEqual(cr.problems(app, [], binaries), [])

    def test_a_missing_framework_fails_even_with_the_right_rpath(self):
        with tempfile.TemporaryDirectory() as root:
            app, binaries = make_app(root, None)
            os.remove(os.path.join(app, "Contents", "Frameworks", "Sentry.framework", "Versions", "A", "Sentry"))
            found = cr.problems(app, ["@executable_path/../Frameworks"], binaries)
            self.assertEqual(len(found), 1, found)

    def test_a_debug_dylib_beside_the_executable_resolves_through_the_main_rpaths(self):
        with tempfile.TemporaryDirectory() as root:
            app, _ = make_app(root, None)
            dylib = os.path.join(app, "Contents", "MacOS", "ShowRecorder.debug.dylib")
            deps = cr.parse_rpath_dependencies(OTOOL_DEPS)
            self.assertEqual(cr.problems(app, ["@executable_path/../Frameworks"], [(dylib, [], deps)]), [])
            self.assertNotEqual(cr.problems(app, ["@executable_path/Frameworks"], [(dylib, [], deps)]), [])


if __name__ == "__main__":
    unittest.main()
