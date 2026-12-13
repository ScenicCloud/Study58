#!/bin/zsh
# Isolated clock and a disposable test app. No access to an actual student's study records.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/Fixture.app/Contents/MacOS" "$T/Display.app/Contents/MacOS" "$T/Display.app/Contents/Resources"
for name in Fixture Display; do
cat > "$T/$name.app/Contents/Info.plist" <<EOF
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>local.study58.guard.${name:l}</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
EOF
done
cp -R Portraits "$T/Display.app/Contents/Resources/"
cat > "$T/fixture.swift" <<'SWIFT'
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 150, y: 180, width: 470, height: 290),
                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
w.title = "58做题家 · 拦截测试窗口"
w.center()
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
DispatchQueue.main.asyncAfter(deadline: .now() + 14) { app.terminate(nil) }
app.run()
SWIFT
xcrun swiftc "$T/fixture.swift" -o "$T/Fixture.app/Contents/MacOS/Fixture"
src=(Sources/*.swift)
xcrun swiftc -parse-as-library -whole-module-optimization ${src:#Sources/Application.swift} Tests/InterceptionChecks.swift -o "$T/Display.app/Contents/MacOS/Display"
codesign --force --sign - "$T/Fixture.app"
codesign --force --sign - "$T/Display.app"
GUARD_FIXTURE="$T/Fixture.app" "$T/Display.app/Contents/MacOS/Display"
