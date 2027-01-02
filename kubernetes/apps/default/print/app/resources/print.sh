#!/bin/sh
set -eu

apk add --no-cache cups-client ipptool ghostscript >/dev/null

# The ET-2810 only accepts PWG Raster at 360x360 dpi in srgb_8; Ghostscript's
# cups device emits a valid RaS2 PWG stream with the required page header.
echo "Rendering PDF to PWG raster..."
gs -q -dNOPAUSE -dBATCH \
    -sDEVICE=cups \
    -sMediaClass=PwgRaster \
    -sMediaType=Stationery \
    -r360x360 \
    -dcupsBitsPerColor=8 \
    -dcupsColorOrder=0 \
    -dcupsColorSpace=19 \
    -dcupsBorderlessScalingFactor=0 \
    -dcupsInteger1=1 \
    -dcupsInteger2=1 \
    -scupsPageSizeName=iso_a4_210x297mm \
    -sOutputFile=/tmp/testpage.pwg /config/testpage.pdf

magic=$(head -c 4 /tmp/testpage.pwg || true)
if [ "$magic" != "RaS2" ]; then
    echo "Generated file is not PWG Raster (magic: '$magic')" >&2
    exit 1
fi

echo "Printing test page..."
# The printer can close the connection after accepting the job without
# sending the Print-Job response; ipptool then reports a transport failure
# even though the job completes. Gate on the IPP status instead of its exit.
log=$(ipptool -T 60 -tv -f /tmp/testpage.pwg ipps://192.168.1.173:631/ipp/print /config/print-job.ipp 2>&1) || true
printf '%s\n' "$log"
if ! printf '%s\n' "$log" | grep -q 'status-code = successful-ok'; then
    echo "IPP Print-Job did not report successful-ok" >&2
    exit 1
fi
