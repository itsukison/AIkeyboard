#!/bin/bash
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/source" "$work/user"
curl -fsSL https://raw.githubusercontent.com/rime/rime-pinyin-simp/0c6861ef7420ee780270ca6d993d18d4101049d0/pinyin_simp.dict.yaml -o "$work/source/pinyin_simp.dict.yaml"
curl -fsSL https://github.com/ghostflyby/librime-xcframework/releases/download/1.18.0-pack.0.0.0/librime-static.xcframework.zip -o "$work/rime.zip"
(cd "$work" && shasum -a 256 -c <<'SUMS'
e341598343a0f0f2035bb1aafc34a7f3bb7887deeecb3f60796262aaa2983e6b  source/pinyin_simp.dict.yaml
9abea526a506ca343bdd46faef76af7cd5281f545232057596b0b094e1486194  rime.zip
SUMS
)
# Rime keeps the first weight for duplicate entries.
mv "$work/source/pinyin_simp.dict.yaml" "$work/upstream.yaml"
sed '/^\.\.\.$/r phrases.tsv' "$work/upstream.yaml" > "$work/source/pinyin_simp.dict.yaml"
unzip -q "$work/rime.zip" -d "$work"
sdk="$work/librime-static.xcframework/macos-arm64_x86_64"
clang++ -std=c++17 -I"$sdk/Headers" deploy.cpp "$sdk/librime.a" -o "$work/deploy"
cp default.yaml pinyin_simp.schema.yaml "$work/source/"
TZ=UTC touch -t 202601010000 "$work/source/"*.yaml
"$work/deploy" "$work/source" "$work/user"
cp "$work/user/build/"{default.yaml,pinyin_simp.schema.yaml,pinyin_simp.table.bin,pinyin_simp.prism.bin} ../Sources/ChinesePinyin/Resources/Rime/
