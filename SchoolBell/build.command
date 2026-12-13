#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
bundle="$stage/58做题家.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$stage/Bell.iconset"
if [[ -f RoomConfig.json ]]; then
    python3 - <<'PYCONFIG'
import json,re
cfg=json.load(open('RoomConfig.json'))
if set(cfg)!= {'url','key'} or not re.fullmatch(r'https://[a-z0-9-]+[.]supabase[.]co',cfg['url']) or not re.fullmatch(r'sb_publishable_[A-Za-z0-9_-]{12,}',cfg['key']):
    raise SystemExit('RoomConfig.json 仅允许项目 URL 和公开的 sb_publishable_ 密钥')
PYCONFIG
    cp RoomConfig.json "$bundle/Contents/Resources/"
fi
cp Info.plist "$bundle/Contents/"
cp -R Portraits "$bundle/Contents/Resources/"
xcrun swiftc -target arm64-apple-macos14.0 -parse-as-library -O -whole-module-optimization Sources/*.swift -o "$bundle/Contents/MacOS/SchoolBell"
xcrun swift Icon.swift "$stage/Bell.iconset"
iconutil -c icns "$stage/Bell.iconset" -o "$bundle/Contents/Resources/Bell.icns"
codesign --force --sign - --identifier local.studycoach.schoolbell "$bundle"
codesign --verify --strict "$bundle"
if [[ ! -f RoomConfig.json && -f "../58做题家.app/Contents/Resources/RoomConfig.json" ]]; then
    echo "现有应用内含联机配置，请先将其复制到 SchoolBell/RoomConfig.json 后重新构建。"
    exit 1
fi
ditto "$bundle" "../58做题家.app"
codesign --verify --strict "../58做题家.app"
echo "已生成 58做题家.app"
