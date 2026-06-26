
# exit on error, undefined variables, or pipe failures
set -euo pipefail

# arguents
if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <youtube_url> <title> <artist> [album] [track_number]"
    exit 1
fi

URL="$1"
TITLE="$2"
ARTIST="$3"
ALBUM="${4:-}"
TRACK="${5:-}"

# check dependencies
command -v yt-dlp >/dev/null 2>&1 || { echo "Error: yt-dlp is required."; exit 1; }
command -v ffmpeg >/dev/null 2>&1 || { echo "Error: ffmpeg is required."; exit 1; }

# get a temporary directory
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading video stream..."

# download the best video and audio
yt-dlp -f "bestvideo+bestaudio/best" --merge-output-format mp4 "$URL" -o "$TMP_DIR/source.mp4"

SOURCE_FILE="$TMP_DIR/source.mp4"

if [ ! -f "$SOURCE_FILE" ]; then
    echo "Error: Download failed."
    exit 1
fi

echo "Extracting cover art from video stream..."

# extract one frame at 00:00:05
# use the same 720x720 crop/scale to make art a square
ffmpeg -hide_banner -stats -nostats -loglevel 0 -y -ss 00:00:05 -i "$SOURCE_FILE" -frames:v 1 \
    -vf "scale=720:720:force_original_aspect_ratio=increase,crop=720:720" \
    "$TMP_DIR/extracted_cover.jpg"

# set output filename
SAFE_TITLE="${TITLE//\//_}"
SAFE_ARTIST="${ARTIST//\//_}"
OUTPUT_FILE="${SAFE_ARTIST}_${SAFE_TITLE}.mp3"

# set metadata
METADATA_ARGS=(-metadata title="$TITLE" -metadata artist="$ARTIST")
[[ -n "$ALBUM" ]] && METADATA_ARGS+=(-metadata album="$ALBUM")
[[ -n "$TRACK" ]] && METADATA_ARGS+=(-metadata track="$TRACK")

echo "Adding cover art, metadata, and normalizing audio..."

# embed cover art and metadata and normalize audio
ffmpeg -hide_banner -stats -nostats -loglevel 0 -y -i "$SOURCE_FILE" -i "$TMP_DIR/extracted_cover.jpg" \
    -map 0:a -map 1:v \
    -af "loudnorm" \
    -c:a libmp3lame -b:a 256k \
    -c:v mjpeg -disposition:v attached_pic \
    "${METADATA_ARGS[@]}" \
    -id3v2_version 3 \
    -threads 0 \
    "$OUTPUT_FILE"

echo "Done! Saved as: $OUTPUT_FILE"
