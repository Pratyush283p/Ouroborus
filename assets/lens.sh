#!/usr/bin/env bash

# If the first argument is an existing image file, search using that image.
# Otherwise, capture a region with slurp.
# Remaining arguments (if any) are the browser command to open the result in.

image=""
cleanup_temp=0

if [ -n "$1" ] && [ -f "$1" ]; then
    image="$1"
    shift
else
    image=$(mktemp --tmpdir caelestia-lens.XXXXXX.png)
    cleanup_temp=1
    trap '[ "$cleanup_temp" -eq 1 ] && rm -f "$image"' EXIT

    region=$(slurp)
    [ -z "$region" ] && exit 0

    if ! grim -g "$region" "$image"; then
        notify-send -a caelestia-shell -u low "Google Lens" "Unable to capture the selected region"
        exit 1
    fi
fi

upload_args=(
    --silent
    --show-error
    --fail
    --retry 2
    --connect-timeout 15
    --user-agent "caelestia-shell"
    --form "files[]=@$image"
    https://uguu.se/upload.php
)

if ! response=$(curl "${upload_args[@]}" 2>/dev/null); then
    notify-send -a caelestia-shell -u low "Google Lens" "Image upload failed"
    exit 1
fi

url=$(printf '%s' "$response" | jq --raw-output '.files[0].url // empty')
if [ -z "$url" ]; then
    notify-send -a caelestia-shell -u low "Google Lens" "Upload returned no image URL"
    exit 1
fi

lens_url="https://lens.google.com/uploadbyurl?url=${url}"
if [ $# -gt 0 ]; then
    setsid -f "$@" "$lens_url" >/dev/null 2>&1
else
    xdg-open "$lens_url" >/dev/null 2>&1
fi
notify-send -a caelestia-shell "Google Lens" "Analysis opened in your browser"
