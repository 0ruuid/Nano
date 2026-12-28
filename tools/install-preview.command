#!/bin/bash
# A personal install from our CI DMG. Never touches the official Nano.app.
set -euo pipefail

fail() { printf 'Nano Preview: %s\n' "$*" >&2; exit 1; }

bundle_id=com.nanoapp.Nano.CIPreview
bundle() { /usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$1/Contents/Info.plist"; }
designated() { /usr/bin/codesign -dr - "$1" 2>&1 | /usr/bin/sed -n '/^\(# \)\{0,1\}designated => /p'; }

sign_preview() {
    local app=$1 identity=$2 framework dr
    local helper="$app/Contents/Resources/MediaControl"
    /usr/bin/codesign --force --timestamp=none --sign "$identity" \
        "$helper/Frameworks/MediaRemoteAdapter.framework" \
        "$helper/lib/media-control/MediaRemoteAdapterTestClient"
    for framework in "$app/Contents/Frameworks/"*.framework; do
        /usr/bin/codesign --force --timestamp=none --sign "$identity" "$framework"
    done
    /usr/bin/codesign --force --timestamp=none --sign "$identity" "$app"
    /usr/bin/codesign --verify --deep --strict "$app"
    dr=$(designated "$app")
    [[ "$dr" == 'designated => '* && "$dr" != *cdhash* ]] || fail 'No stable designated requirement.'
    /usr/bin/codesign --verify -R "=anchor apple generic and identifier \"$bundle_id\"" "$app"
}

check_update_identity() {
    local old=$1 new=$2 old_dr new_dr
    old_dr=$(designated "$old")
    # The first switch from our ad-hoc DMG is intentional.
    if [[ "$old_dr" == '# designated => cdhash '* ]]; then return; fi
    new_dr=$(designated "$new")
    if [[ "$old_dr" != 'designated => '* ]] ||
        ! /usr/bin/codesign --verify -R "=${old_dr#designated => }" "$new" ||
        ! /usr/bin/codesign --verify -R "=${new_dr#designated => }" "$old"; then
        fail 'Signing identity changed. The installed Preview was left untouched.'
    fi
}

cleanup_install() {
    local work=$1 installed=$2
    # Keep the backup if rollback cannot put it back.
    if [[ -d "$work/previous.app" && ! -e "$installed" ]]; then
        /bin/mv "$work/previous.app" "$installed" || {
            printf 'Previous app kept at %s/previous.app\n' "$work" >&2
            return 1
        }
    fi
    /bin/rm -rf -- "$work"
}

main() {
    local here source installed identity identities work cleanup
    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
    source=${1:-"$here/Nano Preview.app"}
    installed='/Applications/Nano Preview.app'
    [[ -d "$source" && "$(bundle "$source")" == "$bundle_id" ]] || fail 'Mount the CI DMG and run the installer next to Nano Preview.app.'
    /usr/bin/codesign --verify --deep --strict "$source" || fail 'The source app has an invalid signature.'
    [[ ! -L "$installed" ]] || fail 'The installed Preview path is a symbolic link.'
    if [[ -e "$installed" && "$(bundle "$installed")" != "$bundle_id" ]]; then
        fail 'The existing app is not Nano Preview. It was left untouched.'
    fi
    if /usr/bin/pgrep -x Nano >/dev/null; then
        fail 'Quit Nano and Nano Preview, then run this installer again.'
    fi

    identities=$(/usr/bin/security find-identity -v -p codesigning | /usr/bin/awk '/"Apple Development: / { print $2 }')
    identity=${NANO_PREVIEW_SIGNING_IDENTITY:-$identities}
    if [[ ! "$identity" =~ ^[A-F0-9]{40}$ ]] || ! /usr/bin/grep -Fxq "$identity" <<< "$identities"; then
        fail 'Need one valid Apple Development identity, or set NANO_PREVIEW_SIGNING_IDENTITY to its fingerprint if there is more than one.'
    fi

    work=$(/usr/bin/mktemp -d /Applications/.nano-preview.XXXXXX) || fail 'Cannot stage an update in /Applications.'
    printf -v cleanup 'cleanup_install %q %q' "$work" "$installed"
    trap "$cleanup" EXIT
    /usr/bin/ditto "$source" "$work/staged.app"
    sign_preview "$work/staged.app" "$identity"
    if [[ -e "$installed" ]]; then
        check_update_identity "$installed" "$work/staged.app"
        /bin/mv "$installed" "$work/previous.app"
    fi
    /bin/mv "$work/staged.app" "$installed"
    printf 'Installed %s with your Apple Development signing identity.\n' "$installed"
    /usr/bin/open "$installed"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then main "$@"; fi
