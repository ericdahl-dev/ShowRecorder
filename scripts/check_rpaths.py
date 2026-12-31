#!/usr/bin/env python3
"""Fails when a Mac app can't find the frameworks it links at launch (#1354: Sentry.framework, Mac 1.3.3 to 1.3.5).

dyld resolves each `@rpath/...` dependency through the LC_RPATH entries of the main executable. A Mac .app keeps its
frameworks in Contents/Frameworks, so it needs `@executable_path/../Frameworks`; the iOS layout's
`@executable_path/Frameworks` finds nothing and the app dies at launch with "Library not loaded".

Usage: check_rpaths.py ShowRecorder.app      (reads `otool -l` and `otool -L`, so it runs on a Mac)
The parsing and resolving are plain functions of otool's text, so scripts/test_check_rpaths.py runs anywhere."""
import os, re, subprocess, sys

sys.dont_write_bytecode = True


def parse_rpaths(otool_l):
    """The LC_RPATH paths in `otool -l` output, in order."""
    paths, in_rpath = [], False
    for line in otool_l.splitlines():
        line = line.strip()
        if line.startswith("cmd "):
            in_rpath = line == "cmd LC_RPATH"
        elif in_rpath and line.startswith("path "):
            paths.append(re.sub(r"\s+\(offset \d+\)$", "", line[len("path "):]))
    return paths


def parse_rpath_dependencies(otool_L):
    """The `@rpath/...` install names in `otool -L` output (the first line is the file itself)."""
    deps = []
    for line in otool_L.splitlines()[1:]:
        m = re.match(r"\s+(@rpath/\S+)", line)
        if m:
            deps.append(m.group(1))
    return deps


def expand(path, executable_dir, loader_dir):
    return path.replace("@executable_path", executable_dir).replace("@loader_path", loader_dir)


def problems(app, main_rpaths, binaries, exists=os.path.exists, isdir=os.path.isdir, listdir=os.listdir):
    """Messages for each @rpath dependency that no rpath resolves, and for a Frameworks folder no rpath reaches.
    `binaries` is a list of (path, rpaths, rpath dependencies): the main executable and the dylibs next to it."""
    executable_dir = os.path.join(app, "Contents", "MacOS")
    frameworks = os.path.join(app, "Contents", "Frameworks")
    out = []
    for binary, rpaths, deps in binaries:
        loader_dir = os.path.dirname(binary)
        # dyld tries the loading image's own rpaths, then the main executable's.
        dirs = [os.path.normpath(expand(p, executable_dir, loader_dir)) for p in rpaths + main_rpaths]
        for dep in deps:
            rest = dep[len("@rpath/"):]
            if not any(exists(os.path.join(d, rest)) for d in dirs):
                out.append("%s needs %s, found under none of its rpaths (%s)"
                           % (os.path.relpath(binary, app), dep, ", ".join(rpaths + main_rpaths) or "no LC_RPATH"))
    if isdir(frameworks) and any(n.endswith(".framework") for n in listdir(frameworks)):
        reach = [os.path.normpath(expand(p, executable_dir, executable_dir)) for p in main_rpaths]
        if os.path.normpath(frameworks) not in reach:
            out.append("Contents/Frameworks holds frameworks, but no LC_RPATH of the main executable points at it "
                       "(has: %s; needs @executable_path/../Frameworks)" % (", ".join(main_rpaths) or "none"))
    return out


def otool(flag, path):
    return subprocess.run(["otool", flag, path], capture_output=True, text=True, check=True).stdout


def check_app(app):
    macos = os.path.join(app, "Contents", "MacOS")
    name = os.path.splitext(os.path.basename(app.rstrip("/")))[0]
    main = os.path.join(macos, name)
    if not os.path.isfile(main):
        return ["no executable at %s" % main]
    main_rpaths = parse_rpaths(otool("-l", main))
    # A Debug build keeps the app's code in NAME.debug.dylib beside the executable, and Sentry is linked from there.
    paths = [main] + sorted(os.path.join(macos, f) for f in os.listdir(macos) if f.endswith(".dylib"))
    binaries = [(p, [] if p == main else parse_rpaths(otool("-l", p)), parse_rpath_dependencies(otool("-L", p)))
                for p in paths]
    return problems(app, main_rpaths, binaries)


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    found = check_app(argv[1])
    for message in found:
        print("FAIL: " + message)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
