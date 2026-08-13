#!/usr/bin/env bash
#
# Release gate for Palabra. Run it, read it, and only then upload anything.
#
# This exists because the strongest claim the product makes — "this app makes no
# network calls" — is only finally true or false in artifacts that a Dart test
# cannot see: the MERGED Android manifest, which is an output of a real Gradle
# build, and the built iOS bundle. `app/test/no_network_test.dart` guards the
# dependency graph, our own source and the manifest SOURCE; this script guards
# the thing that actually installs on a phone.
#
# Usage:
#   tools/verify_release.sh            # Android + Dart guards, and iOS on macOS
#   tools/verify_release.sh --no-ios   # skip the iOS build
#
# Exit status is 0 only if every check passed.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="$repo_root/app"
skip_ios=0
[[ "${1:-}" == "--no-ios" ]] && skip_ios=1

failures=0

say()  { printf '\n\033[1m== %s\033[0m\n' "$*"; }
pass() { printf '   \033[32mok\033[0m   %s\n' "$*"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$*"; failures=$((failures + 1)); }

cd "$app_dir"

# ---------------------------------------------------------------------------
say "Static guards"
# ---------------------------------------------------------------------------

if flutter test test/no_network_test.dart >/tmp/palabra_no_network.log 2>&1; then
  pass "no_network_test.dart"
else
  fail "no_network_test.dart — see /tmp/palabra_no_network.log"
fi

if flutter analyze >/tmp/palabra_analyze.log 2>&1; then
  pass "flutter analyze"
else
  fail "flutter analyze — see /tmp/palabra_analyze.log"
fi

# ---------------------------------------------------------------------------
say "Android release build"
# ---------------------------------------------------------------------------

if [[ ! -f android/key.properties ]]; then
  fail "android/key.properties is missing — the build will be DEBUG-SIGNED and cannot be uploaded"
fi

if flutter build apk --release >/tmp/palabra_apk.log 2>&1; then
  pass "flutter build apk --release"
else
  fail "flutter build apk --release — see /tmp/palabra_apk.log"
fi

apk="build/app/outputs/flutter-apk/app-release.apk"

# The merged manifests are what the manifest merger actually produced, after
# every plugin's manifest has been folded in. AGP writes several of them under
# names that move between versions, so they are found rather than assumed — and
# all of them are checked, because checking whichever one `head -1` happened to
# return is how a guard turns into a decoration.
merged_count=0
while IFS= read -r merged; do
  merged_count=$((merged_count + 1))
  if grep -q 'android.permission.INTERNET' "$merged"; then
    fail "MERGED release manifest declares INTERNET: $merged"
  fi
done < <(find build/app/intermediates -path '*release*' -name 'AndroidManifest.xml' -print 2>/dev/null)

if (( merged_count == 0 )); then
  fail "could not locate a merged release manifest under build/app/intermediates"
else
  pass "$merged_count merged release manifest(s), none declaring INTERNET"
fi

# aapt2 reads the binary manifest inside the APK itself — the last word, after
# the merger, after minification, after packaging.
aapt2="$(find "${ANDROID_HOME:-$HOME/Library/Android/sdk}/build-tools" -name aapt2 2>/dev/null | sort -r | head -1 || true)"
if [[ -n "$aapt2" && -f "$apk" ]]; then
  permissions="$("$aapt2" dump permissions "$apk" 2>/dev/null || true)"
  if grep -q 'android.permission.INTERNET' <<<"$permissions"; then
    fail "the packaged APK requests INTERNET"
  else
    pass "packaged APK requests no INTERNET permission"
  fi

  badging="$("$aapt2" dump badging "$apk" 2>/dev/null || true)"
  if grep -q "package: name='com.koolzone.palabra'" <<<"$badging"; then
    pass "applicationId is com.koolzone.palabra"
  else
    fail "unexpected applicationId: $(grep -o "package: name='[^']*'" <<<"$badging" | head -1)"
  fi
  if grep -q "application-label:'Palabra'" <<<"$badging"; then
    pass "launcher label is Palabra"
  else
    fail "unexpected launcher label: $(grep -o "application-label:'[^']*'" <<<"$badging" | head -1)"
  fi
else
  fail "aapt2 not found (set ANDROID_HOME) — the binary manifest was not checked"
fi

# ---------------------------------------------------------------------------
if [[ "$skip_ios" == 0 && "$(uname)" == "Darwin" ]]; then
  say "iOS release build"

  if flutter build ios --release --no-codesign >/tmp/palabra_ios.log 2>&1; then
    pass "flutter build ios --release --no-codesign"
  else
    fail "flutter build ios --release --no-codesign — see /tmp/palabra_ios.log"
  fi

  plist="build/ios/iphoneos/Runner.app/Info.plist"
  if [[ -f "$plist" ]]; then
    read_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null || echo "<missing>"; }

    for check in \
      "CFBundleIdentifier|com.koolzone.palabra" \
      "CFBundleName|Palabra" \
      "CFBundleDevelopmentRegion|ru" \
      "ITSAppUsesNonExemptEncryption|false"
    do
      key="${check%%|*}"; want="${check##*|}"
      got="$(read_key "$key")"
      if [[ "$got" == "$want" ]]; then
        pass "$key = $got"
      else
        fail "$key = $got (expected $want)"
      fi
    done

    orientations="$(/usr/libexec/PlistBuddy -c 'Print :UISupportedInterfaceOrientations' "$plist" 2>/dev/null || true)"
    if grep -qi 'landscape' <<<"$orientations"; then
      fail "iPhone still permits landscape"
    else
      pass "iPhone is portrait only"
    fi
  else
    fail "built Info.plist not found at $plist"
  fi
fi

# ---------------------------------------------------------------------------
say "Result"
# ---------------------------------------------------------------------------

if (( failures == 0 )); then
  printf '   \033[32mAll checks passed.\033[0m\n\n'
  exit 0
fi

printf '   \033[31m%d check(s) failed. Do not upload.\033[0m\n\n' "$failures"
exit 1
