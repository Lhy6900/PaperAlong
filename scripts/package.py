"""Build and test a self-contained, universal macOS disk image from a clean checkout."""
import hashlib
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import zipfile

from dmgbuild import build_dmg

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "Source"
TOOLS = ROOT / "scripts"
CACHE = ROOT / ".build" / "deps"
ARCHS = ("arm64", "x86_64")
PYTHON_URL = "https://www.python.org/ftp/python/3.13.13/python-3.13.13-macos11.pkg"
PYTHON_SHA = "a909cb655af5db67d5a90b3603437a1d58bec3446d624e4034e278ac62023cc9"


def run(*args, **kw):
    subprocess.run(args, check=True, **kw)


def sign(path):
    run("codesign", "--force", "--sign", "-", path)


def python_package(work):
    pkg = CACHE / "python-3.13.13.pkg"
    if not pkg.exists():
        temp = work / "python.pkg"
        run("curl", "-q", "--fail", "--location", "--proto", "=https", "--retry", "2",
            "--silent", "--show-error", "--output", temp, PYTHON_URL)
        if hashlib.sha256(temp.read_bytes()).hexdigest() != PYTHON_SHA:
            raise RuntimeError("Unexpected Python installer hash")
        temp.replace(pkg)
    if hashlib.sha256(pkg.read_bytes()).hexdigest() != PYTHON_SHA:
        raise RuntimeError("Invalid cached Python installer")
    run("pkgutil", "--check-signature", pkg, stdout=subprocess.PIPE)
    # Expand the signed installer without installing anything on the host.
    run("pkgutil", "--expand-full", pkg, work / "framework")
    return work / "framework/Python_Framework.pkg/Payload/Versions/3.13"


def add_interpreter(work, contents):
    framework = python_package(work)
    std = framework / "lib/python3.13"
    res = contents / "Resources"
    modules = res / "Modules"
    modules.mkdir()
    dylib = contents / "Frameworks/libpython3.13.dylib"
    dylib.parent.mkdir()
    shutil.copyfile(framework / "Python", dylib)
    run("install_name_tool", "-id", "@executable_path/../Frameworks/" + dylib.name, dylib)
    sign(dylib)
    shutil.copyfile(std / "LICENSE.txt", res / "Python-LICENSE.txt")
    # Only include runtime modules whose native dependencies are provided by macOS.
    for module in sorted((std / "lib-dynload").glob("*.so")):
        if module.name.startswith(("_test", "_ctypes_test", "xx", "_xx", "_curses", "_tkinter", "_hashlib", "_ssl")):
            continue
        dependencies = subprocess.check_output(["otool", "-L", module], text=True)
        if "\t/Library/" in dependencies:
            raise RuntimeError(f"Non-portable module {module.name}")
        shutil.copyfile(module, modules / module.name)
    omit = {"test", "tests", "idlelib", "turtledemo", "ensurepip", "venv", "site-packages", "tkinter"}
    with zipfile.ZipFile(res / "stdlib.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for item in sorted(std.rglob("*.py")):
            name = item.relative_to(std)
            if omit.isdisjoint(name.parts):
                archive.write(item, str(name))
    run("xcrun", "clang", "-mmacosx-version-min=14.0", "-arch", "arm64", "-arch", "x86_64",
        "-I", framework / "include/python3.13", TOOLS / "launcher.c", dylib, "-o", res / "bandu")
    sign(res / "bandu")
    shutil.copyfile(SRC / "bandu", res / "reading.py")


def add_pdf(work, res):
    # pip verifies each platform wheel against the hashes in requirements.txt.
    platforms = {"arm64": "macosx_11_0_arm64", "x86_64": "macosx_10_9_x86_64"}
    for arch, platform in platforms.items():
        run("/usr/bin/python3", "-I", "-m", "pip", "install", "--disable-pip-version-check",
            "--only-binary=:all:", "--no-deps", "--no-compile", "--platform", platform,
            "--require-hashes", "-r", ROOT / "requirements.txt", "--target", work / arch)
    target = res / "pymupdf"
    target.mkdir()
    for item in sorted((work / "arm64/pymupdf").iterdir()):
        other = work / "x86_64/pymupdf" / item.name
        dest = target / item.name
        if item.suffix in (".so", ".dylib"):
            run("lipo", "-create", item, other, "-output", dest)
            sign(dest)
        elif item.suffix == ".py":
            if item.read_bytes() != other.read_bytes():
                raise RuntimeError("Platform dependent Python module: " + item.name)
            shutil.copyfile(item, dest)
    meta = next((work / "arm64").glob("pymupdf-*.dist-info"))
    (res / meta.name).mkdir()
    for name in ("COPYING", "METADATA"):
        shutil.copyfile(meta / name, res / meta.name / name)


def compile_ui(work, contents):
    bins = []
    for arch in ARCHS:
        binary = work / ("Bandu-" + arch)
        run("xcrun", "swiftc", "-Osize", "-whole-module-optimization", "-swift-version", "5",
            "-target", arch + "-apple-macosx14.0", "-o", binary, *sorted(SRC.glob("*.swift")),
            "-framework", "SwiftUI", "-framework", "AppKit", "-framework", "PDFKit", "-framework", "WebKit")
        bins.append(binary)
    run("lipo", "-create", *bins, "-output", contents / "MacOS/Bandu")


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    version = plistlib.loads((SRC / "Info.plist").read_bytes())["CFBundleShortVersionString"]
    output = ROOT / "dist" / f"PaperAlong-{version}.dmg"
    output.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT / ".build") as temporary:
        work = Path(temporary)
        app = work / "伴读.app"
        contents = app / "Contents"
        res = contents / "Resources"
        res.mkdir(parents=True)
        (contents / "MacOS").mkdir()
        shutil.copyfile(SRC / "Info.plist", contents / "Info.plist")
        shutil.copytree(SRC / "Math", res / "Math")
        for item in [*SRC.glob("*.py"), *SRC.glob("*.md"), SRC / "AppIcon.icns", ROOT / "THIRD_PARTY_NOTICES.md"]:
            shutil.copyfile(item, res / item.name)
        if (ROOT / "LICENSE").is_file():
            shutil.copyfile(ROOT / "LICENSE", res / "LICENSE")
        add_interpreter(work, contents)
        add_pdf(work, res)
        compile_ui(work, contents)
        sign(app)
        run(TOOLS / "test.sh", app)
        run("xcrun", "swift", TOOLS / "installer.swift", cwd=work)
        disk = work / output.name
        old = Path.cwd()
        try:
            os.chdir(work)
            build_dmg(str(disk), "PaperAlong " + version, settings_file=str(TOOLS / "dmg-settings.py"))
        finally:
            os.chdir(old)
        run("hdiutil", "verify", disk, stdout=subprocess.PIPE)
        disk.replace(output)
    print("Built", output.name, "SHA-256", hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
