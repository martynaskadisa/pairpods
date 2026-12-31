#!/bin/sh
# Adds the glow and encodes rendered frames for the site.
# visuals/encode.sh FRAMES_DIR OUT_DIR
set -e
IN=$1 OUT=$2
# Only blue light glows: the key is blue minus red, so the white shell stays crisp.
KEY="colorchannelmixer=rr=-0.25:rb=0.25:gr=-0.5:gg=0:gb=0.5:br=-1:bb=1"
GLOW="format=gbrpf32le,split[a][b];[b]$KEY,curves=all='0/0 0.3/0 1/1',gblur=sigma=38[c];[a][c]blend=all_mode=screen:all_opacity=0.9,format=gbrp"
YUV="scale=out_color_matrix=bt709:out_range=tv"
# Keyframes where the site jumps to: the start, the loop and the exit
KEYS="-force_key_frames 0,3.9,8.7"
TAGS="-color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv"

ffmpeg -y -v error -framerate 60 -i "$IN/%04d.png" -vf "$GLOW,$YUV,format=yuv420p" \
    -c:v libx264 -preset veryslow -crf 21 $KEYS $TAGS -movflags +faststart "$OUT/film.mp4"
ffmpeg -y -v error -framerate 60 -i "$IN/%04d.png" -vf "$GLOW,$YUV,format=yuv420p10le" \
    -c:v libsvtav1 -preset 4 -crf 30 $KEYS $TAGS -movflags +faststart "$OUT/film-av1.mp4"
