#!/usr/bin/env bash
src=$1 out=$2 max=${3:-1600}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ext=${src##*.}
ext=${ext,,}
case $ext in
jpg | jpeg) coder=jpeg ;;
tif | tiff) coder=tiff ;;
png | gif | webp | bmp | svg | avif | ico) coder=$ext ;;
*)
  echo "not an image: $src" >&2
  exit 1
  ;;
esac

magick -background none "${coder}:${src}[0]" -auto-orient -resize "${max}x${max}>" "png:$tmp/out.png"
mv "$tmp/out.png" "$out"
magick identify -format '%w %h' "$out"
