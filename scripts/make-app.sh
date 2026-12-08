#!/bin/bash
# Build Splitvox and package it as a proper .app bundle.
# A real bundle keeps TCC permission stable across rebuilds: macOS binds
# microphone and audio-recording consent to the bundle id plus the code
# signature, not to the raw binary path.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> Building (release)…"
# Xcode's resource accessor searches Contents/Resources. The native SwiftPM
# accessor only searches the .app root, where codesign rejects extra contents.
swift build --build-system xcode -c release

BIN_DIR="$(swift build --build-system xcode -c release --show-bin-path)"
BIN="$BIN_DIR/Splitvox"
RESOURCE_BUNDLE="$BIN_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle"
APP="Splitvox.app"
MACOS="$APP/Contents/MacOS"
RESOURCES="$APP/Contents/Resources"

if [ ! -d "$RESOURCE_BUNDLE" ]; then
    echo "Missing required resource bundle: $RESOURCE_BUNDLE" >&2
    exit 1
fi

rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"
cp "$BIN" "$MACOS/Splitvox"
cp -R "$RESOURCE_BUNDLE" "$RESOURCES/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Splitvox</string>
    <key>CFBundleDisplayName</key><string>Splitvox</string>
    <key>CFBundleIdentifier</key><string>io.github.tori-create-7991.splitvox</string>
    <key>CFBundleExecutable</key><string>Splitvox</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSMicrophoneUsageDescription</key><string>会議中のあなたの発言を録音し、端末内で文字起こしするために使用します。設定で自動記録を有効にした場合、会議の検出により自動的に開始することがあります。音声が外部に送信されることはありません。</string>
    <!--
      Declared defensively. macOS 26's SpeechAnalyzer consumes buffers we supply
      and no SFSpeechRecognizer authorization call exists in the tree, so this
      prompt is never shown today. Kept because hitting a TCC-protected API
      without its usage string terminates the process rather than failing.
    -->
    <key>NSSpeechRecognitionUsageDescription</key><string>録音した会議音声を端末内で文字起こしするために使用します。音声が外部に送信されることはありません。</string>
    <!--
      Required for the Core Audio process tap. Without this key macOS never
      prompts, and AudioHardwareCreateProcessTap still succeeds — it just
      delivers digital silence forever. Verified against Zoom and Krisp, which
      both ship this key to capture other applications' audio.
    -->
    <key>NSAudioCaptureUsageDescription</key><string>会議相手の音声を録音し、端末内で文字起こしするために使用します。設定で自動記録を有効にした場合、会議の検出により自動的に開始することがあります。音声が外部に送信されることはありません。</string>
</dict>
</plist>
PLIST

# --- Code signing -----------------------------------------------------------
# Sign with a STABLE self-signed identity so the Designated Requirement is tied
# to the certificate rather than the per-build cdhash. Without this, macOS
# forgets microphone consent on every rebuild.
#
# A self-signed certificate is untrusted (CSSMERR_TP_NOT_TRUSTED) so it never
# appears under "valid identities only", but codesign can still sign with it —
# hence no -v on find-identity.
PRIMARY_IDENTITY="${SPLITVOX_SIGN_IDENTITY:-splitvox Self-Signed}"

AVAILABLE="$(security find-identity -p codesigning 2>/dev/null || true)"

if printf '%s' "$AVAILABLE" | grep -qF "$PRIMARY_IDENTITY"; then
    SIGN_IDENTITY="$PRIMARY_IDENTITY"
else
    SIGN_IDENTITY=""
fi

if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> Signing with stable identity: '$SIGN_IDENTITY'"
    codesign --force --sign "$SIGN_IDENTITY" "$APP"
else
    echo "!! No stable code-signing identity found — using AD-HOC."
    echo "   (Microphone permission will reset on every rebuild.)"
    echo "   One-time fix: Keychain Access → Certificate Assistant → Create a Certificate"
    echo "     Name='$PRIMARY_IDENTITY', Identity Type='Self Signed Root', Type='Code Signing'."
    echo "   Or point SPLITVOX_SIGN_IDENTITY at an identity you already have."
    codesign --force --sign - "$APP"
fi

codesign --verify --strict "$APP"

echo "==> Built $APP"
echo "    Run with:  open $APP"
