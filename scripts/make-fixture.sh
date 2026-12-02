#!/bin/sh
set -eu

if [ $# -ne 2 ]; then
    echo "usage: $0 <music folder to sample, read only> <new fixture folder>" >&2
    exit 1
fi
source="$1"
fixture="$2"
[ -e "$fixture" ] && { echo "$fixture already exists" >&2; exit 1; }

all="$(mktemp)"
files="$(mktemp)"
find "$source" -type f \( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.wav' -o -iname '*.aif*' -o -iname '*.m4a' \) \
    -not -path '*/.*' -not -path '*.musiclibrary/*' | sort -R > "$all"
grep -i '\.flac$' "$all" | head -40 > "$files"
grep -iv '\.flac$' "$all" | head -220 >> "$files"
rm "$all"
[ "$(wc -l < "$files")" -ge 260 ] || { echo "need at least 40 FLAC and 220 other audio files in $source" >&2; exit 1; }

place() {
    mkdir -p "$(dirname "$fixture/$2")"
    cp -c "$1" "$fixture/$2" 2>/dev/null || cp "$1" "$fixture/$2"
    touch -t "$3" "$fixture/$2"
}

i=0
while IFS= read -r file; do
    i=$((i + 1))
    name="$(basename "$file")"
    if [ $i -le 40 ]; then
        place "$file" "Old Rips/CD 2008/$name" 200801010000
    elif [ $i -le 44 ]; then
        place "$file" "House/$name" 201203010000
        place "$file" "Techno/Copies/$name" 201505010000
    elif [ $i -le 46 ]; then
        place "$file" "House/Doubles/$name" 201106010000
        place "$file" "House/Doubles/copy of $name" 201106010000
    elif [ $i -le 50 ]; then
        place "$file" "_Archive/$name" 200501010000
    else
        year=$((2013 + i % 12))
        place "$file" "Crates/$year/$name" "${year}06010000"
    fi
done < "$files"
rm "$files"
mkdir -p "$fixture/Music.musiclibrary"
echo "$fixture"
