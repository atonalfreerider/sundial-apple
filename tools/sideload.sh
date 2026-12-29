#!/usr/bin/env bash
# Installs the latest CI build of Sundial on the iPhone plugged into this Linux PC, signed with a
# free or paid Apple Account through Plume Impactor's command line (plumesign).
#
#   tools/sideload.sh            download the newest Sideload build of main and install it
#   tools/sideload.sh FILE.ipa   install that file
#
# Sign in once first, in your own terminal (it asks for the password and the 2FA code):
#   plumesign account login -u you@example.com
#
# A free account's signature lasts 7 days: run this again to renew it. Installing over the old
# copy keeps the app's settings.
set -euo pipefail

repo=atonalfreerider/sundial-apple
plumesign=${PLUMESIGN:-plumesign}
command -v "$plumesign" >/dev/null || {
    echo "plumesign not found: get it from https://github.com/claration/impactor/releases" >&2
    exit 1
}
if "$plumesign" account list 2>&1 | grep -q "No accounts found"; then
    echo "Not signed in. Run: plumesign account login -u <your Apple Account email>" >&2
    exit 1
fi

# usbmuxd serves the list of attached devices; asking it needs no extra tools.
udid=${UDID:-$(python3 - <<'PY'
import plistlib, socket, struct

request = plistlib.dumps({"MessageType": "ListDevices", "ClientVersionString": "sideload",
                          "ProgName": "sideload"})
with socket.socket(socket.AF_UNIX) as s:
    s.connect("/var/run/usbmuxd")
    s.sendall(struct.pack("<IIII", 16 + len(request), 1, 8, 1) + request)
    reader = s.makefile("rb")
    length = struct.unpack("<IIII", reader.read(16))[0]
    devices = plistlib.loads(reader.read(length - 16))["DeviceList"]
for device in devices:
    properties = device["Properties"]
    if properties.get("ConnectionType") == "USB":
        serial = properties["SerialNumber"]
        # Newer iPhones report the UDID without its dash.
        print(serial[:8] + "-" + serial[8:] if len(serial) == 24 else serial)
        break
PY
)}
[ -n "$udid" ] || { echo "No iPhone on USB: plug it in, unlock it and tap Trust." >&2; exit 1; }

ipa=${1:-}
if [ -z "$ipa" ]; then
    run=$(gh run list --repo "$repo" --workflow sideload.yml --branch main --status success \
        --limit 1 --json databaseId --jq '.[0].databaseId')
    [ -n "$run" ] || { echo "No successful Sideload run on main yet." >&2; exit 1; }
    dir=$(mktemp -d)
    trap 'rm -rf "$dir"' EXIT
    gh run download "$run" --repo "$repo" --name sideload-ipa --dir "$dir"
    ipa=$dir/Sundial-sideload.ipa
fi

"$plumesign" sign --package "$ipa" --apple-id --register-and-install --udid "$udid"
echo "Installed. If iOS says the developer is untrusted: Settings → General → VPN & Device Management."
