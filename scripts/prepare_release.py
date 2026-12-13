"""Assemble upload-ready GitHub release assets from the two local client builds."""
import hashlib
import plistlib
import re
import shutil
import subprocess
import zipfile
from pathlib import Path
from xml.etree import ElementTree

root = Path(__file__).resolve().parents[1]
app = root / "58做题家.app"
info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
version = ElementTree.parse(root / "Windows/App/Study58.csproj").findtext(".//Version")
if not re.fullmatch(r"(0|[1-9][0-9]{0,4})(\.(0|[1-9][0-9]{0,4})){2}", version):
    raise SystemExit("需要三段式版本号")
if info["CFBundleShortVersionString"] != version or info["CFBundleIdentifier"] != "local.studycoach.schoolbell":
    raise SystemExit("Mac 和 Windows 版本不一致，请重新构建")
subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
prefix = f"Study58-{version}-"
out = root / "dist" / ("v" + version)
out.mkdir(parents=True, exist_ok=True)
mac = out / (prefix + "macOS-arm64.zip")
with zipfile.ZipFile(mac, "w", zipfile.ZIP_DEFLATED) as archive:
    for f in sorted(app.rglob("*")):
        if f.is_symlink():
            raise SystemExit("Mac 包含不支持的符号链接")
        if f.is_file() and not f.name.startswith("."):
            archive.write(f, f.relative_to(root))
files = [mac]
for suffix in ["Windows-x64-Setup.exe", "Windows-x64-Portable.zip"]:
    src = root / (prefix + suffix)
    if suffix.endswith(".zip"):
        with zipfile.ZipFile(src) as archive:
            if archive.testzip():
                raise SystemExit("免安装包已损坏")
            binary = archive.read("Study58/Study58.exe")
    else:
        binary = src.read_bytes()
    if not binary.startswith(b"MZ") or version.encode("utf-16-le") not in binary:
        raise SystemExit("Windows 版本不一致，请重新构建")
    files.append(Path(shutil.copyfile(src, out / src.name)))
with (out / "SHA256SUMS.txt").open("w", encoding="ascii") as sums:
    for f in sorted(files):
        print(hashlib.sha256(f.read_bytes()).hexdigest(), f.name, sep="  ", file=sums)
print("请将以下目录中的三个安装包和校验文件附到 GitHub 正式发布版 v" + version)
print(out)
