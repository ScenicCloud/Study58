from pathlib import Path
import zipfile, subprocess, tempfile, hashlib, os
base=Path(__file__).resolve().parent
dist=base.parent
from xml.etree import ElementTree
version = ElementTree.parse(base/"App/Study58.csproj").findtext(".//Version")
name=f"Study58-{version}-Windows-x64"
with tempfile.TemporaryDirectory() as tmp:
    work=Path(tmp).resolve()
    pub=work/"win-x64"
    subprocess.run(["dotnet","restore","App/Study58.csproj","--locked-mode"],cwd=base,check=True)
    subprocess.run(["dotnet","publish","App/Study58.csproj","--no-restore","-c","Release","-r","win-x64","--self-contained","true","-o",str(pub)],cwd=base,check=True)
    files=sorted(f.relative_to(pub) for f in pub.rglob("*") if f.is_file())
    dirs=sorted((f.relative_to(pub) for f in pub.rglob("*") if f.is_dir()),key=lambda d:-len(d.parts))
    remove=work/"remove.nsh"
    with remove.open("w",encoding="utf-8-sig") as stream:
        for action,items in [("Delete",files),("RMDir",dirs)]:
            for rel in items:
                path=str(rel).replace("/","\\")
                print(f'{action} "$INSTDIR\\{path}"',file=stream)
    exe=dist/(name+"-Setup.exe")
    portable=dist/(name+"-Portable.zip")
    cmd=["makensis","-V2","-INPUTCHARSET","UTF8","-DVERSION="+version,"-DSRC="+str(pub),"-DOUT="+str(exe),"-DREMOVE_LIST="+str(remove),str(base/"installer/Study58.nsi")]
    subprocess.run(cmd,check=True)
    with zipfile.ZipFile(portable,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for f in files:z.write(pub/f,"Study58/"+f.as_posix())
    with zipfile.ZipFile(portable) as z:assert not z.testzip()
    for f in [exe,portable]:print(f.name,len(f.read_bytes()),hashlib.sha256(f.read_bytes()).hexdigest())
