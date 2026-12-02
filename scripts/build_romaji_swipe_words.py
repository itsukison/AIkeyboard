"""Build a compact swipe vocabulary from the pinned azooKey Dictionary/louds directory."""
import re
import struct
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "Sources/JapaneseKeyboardCore"
spellings = {}
for roman, kana in re.findall(r'"([a-z]+)": "([^"]+)"', (root / "Romaji.swift").read_text()):
    spellings.setdefault(kana, roman)
spellings.update({"し": "shi", "ち": "chi", "つ": "tsu", "ふ": "fu", "じ": "ji"})


def romanize(ruby):
    kana = "".join(chr(ord(c) - 96) if "ァ" <= c <= "ヶ" else c for c in ruby)
    letters = []
    while kana:
        if kana.startswith("っ") and len(kana) > 1:
            after = spellings.get(kana[1], "")
            if not after or after[0] in "aeioun":
                return
            letters.append(after[0])
            kana = kana[1:]
        else:
            token = next((kana[:n] for n in (2, 1) if kana[:n] in spellings), None)
            if not token:
                return
            spelling = spellings[token]
            if token == "ん" and (len(kana) == 1 or kana[1] in "あいうえおなにぬねのやゆよ"):
                spelling = "nn"
            letters.append(spelling)
            kana = kana[len(token):]
    return "".join(letters)


def main(directory):
    scores = {}
    for path in sorted(directory.glob("*.loudstxt3")):
        data = path.read_bytes()
        count, = struct.unpack_from("<H", data)
        offsets = struct.unpack_from(f"<{count}I", data, 2)
        for start, end in zip(offsets, (*offsets[1:], len(data))):
            if end <= start + 2:
                continue
            n, = struct.unpack_from("<H", data, start)
            ruby = data[start + 2 + n * 10:end].split(b"\t", 1)[0].decode()
            if not re.fullmatch("[ァ-ヶ]{2,12}", ruby) or not n:
                continue
            score = max(struct.unpack_from("<f", data, start + 8 + i * 10)[0] for i in range(n))
            scores[ruby] = max(score, scores.get(ruby, -float("inf")))
    words = {}
    for reading in sorted(scores, key=lambda r: (-scores[r], r)):
        word = romanize(reading)
        if word:
            words[word] = None
        if len(words) == 32000:
            break
    buckets = [bytearray() for _ in range(26 * 26)]
    for word in words:
        bucket = (ord(word[0]) - ord("a")) * 26 + ord(word[-1]) - ord("a")
        buckets[bucket].extend(word.encode("ascii") + b"\n")
    offsets = [(len(buckets) + 1) * 4]
    for bucket in buckets:
        offsets.append(offsets[-1] + len(bucket))
    header = struct.pack(f"<{len(offsets)}I", *offsets)
    (root / "Resources/romaji_swipe_words.bin").write_bytes(header + b"".join(buckets))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
