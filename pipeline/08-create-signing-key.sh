#!/bin/sh
# Once: create a Cloudflare Stream signing key for /api/play (signed playback).
#   sh pipeline/08-create-signing-key.sh
# Asks for a Cloudflare API token with Account > Stream > Edit in a password box
# (nothing to paste into Terminal), then prints the key id and puts the pem on
# the clipboard. Put them in Netlify as STREAM_KEY_ID and STREAM_KEY_PEM.
# Never put a token in this file.
ACCOUNT="${CF_ACCOUNT_ID:-44f8bdda2dafeb8cbd86d910abcd04df}"
TOKEN="$CF_API_TOKEN"
if [ -z "$TOKEN" ]; then
  TOKEN=$(osascript -e 'text returned of (display dialog "Paste the Cloudflare API token (Account > Stream > Edit)" default answer "" with hidden answer with title "HCA Stream signing key" buttons {"Cancel", "OK"} default button "OK")' 2>/dev/null) || { echo "Cancelled."; exit 1; }
fi
TOKEN=$(printf '%s' "$TOKEN" | tr -d '[:space:]"'"'")
[ -n "$TOKEN" ] || { echo "No token given."; exit 1; }
echo "Asking Cloudflare for a signing key (account ${ACCOUNT})..."
OUT=$(curl -sS --max-time 30 -X POST "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT/stream/keys" \
  -H "Authorization: Bearer $TOKEN") || { echo "Couldn't reach Cloudflare (network or VPN?)."; exit 1; }
printf '%s' "$OUT" | python3 -c '
import json, sys, subprocess
try:
    d = json.load(sys.stdin)
except Exception:
    print("Cloudflare sent something unexpected:"); sys.exit(1)
if not d.get("success"):
    for e in d.get("errors", []):
        print("Cloudflare error %s: %s" % (e.get("code"), e.get("message")))
    sys.exit(1)
r = d["result"]
subprocess.run(["pbcopy"], input=r["pem"].encode(), check=True)
print()
print("Done. In Netlify (HCA site > Site configuration > Environment variables) add:")
print()
print("  STREAM_KEY_ID  =", r["id"])
print("  STREAM_KEY_PEM = (already on your clipboard: just paste it, Cmd+V)")
print()
print("Add STREAM_KEY_PEM first, while it is still on the clipboard.")
'
