"""Builds the big Turkish word list (android/app/src/main/assets/words_tr_big.txt).

    python tool/build_big_list.py <folder with tr_50k.txt, index.dic, index.aff>

tr_50k.txt: the 50,000 most used words of Turkish film subtitles, most used first, from
https://github.com/hermitdave/FrequencyWords (content CC BY-SA 4.0). index.dic / index.aff: the
Turkish spelling dictionary from https://github.com/wooorm/dictionaries (MIT), used here only to
leave out misspellings, foreign words and names; nothing of it goes into the app.
"""
import pathlib
import re
import sys
from collections import Counter, defaultdict

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "android/app/src/main/assets"
# Right, but not in the speller.
KEEP = set(
    "onu onun ondan onunla alacakaranlık üzerlerine üzerlerinde özgüven sensör sensörler sensörleri farkındalık "
    "çevrimiçi altyazı altyazılar önyargı önyargılı yegâne ayçiçeği alçakgönüllü".split()
)
KEEP_STARTS = ("büyükanne", "büyükbaba", "hükümet", "eşcinsel", "köpekbalı")
# Capitalised words of the speller that are not names here.
NOT_NAMES = set("taki taylor helen bender mina okay anka oyum marks samir orion tonya talia nami keys said babi "
                "perrin noelle selma havva yale şarki internet noel araf hamburg".split()) - {"hamburg", "noel"}
# Not rude enough to hide when typed, but nothing a keyboard should come up with by itself.
RUDE = re.compile(r"sıç(?!ra|an|rı|ray)|kıç|piç|bok(?!s)|osur|porno|penis|vajina|mastürb|sikt|fahiş|kaltağ|kahpe|kancığ|sürtüğ|"
                  r"yavşağ|puşt|götü|becerdiğim|koyduğum|koyayım$|sokayım$|ananı|lezbiyen|seks|orgazm|boşal(?!t)|zenci|ibne")
LETTERS = re.compile(r"[abcçdefgğhıijklmnoöprsştuüvyzâîû]{2,24}")


def low(s: str) -> str:
    return s.replace("I", "ı").replace("İ", "i").lower()


# Rare next to a lookalike with other marks, but words of their own.
REAL = {"uç", "sure", "sür", "askı", "basında", "basından", "yasama", "kısmi", "iri", "kır", "kıs"}


def fold(s: str) -> str:
    return low(s).translate(str.maketrans("çğıöşüâîû", "cgiosuaiu"))


def load_speller(folder: pathlib.Path):
    """Words with their ending groups, and the endings: text -> [(group, cut, condition)]."""
    words: dict[str, set[str]] = defaultdict(set)
    for line in (folder / "index.dic").read_text(encoding="utf-8").splitlines()[1:]:
        w, _, flags = line.strip().partition("/")
        if w:
            words[w].update(f for f in flags.split()[0].split(",") if f) if flags else words[w]
    ends = defaultdict(list)
    for line in (folder / "index.aff").read_text(encoding="utf-8").splitlines():
        p = line.split()
        if len(p) >= 5 and p[0] == "SFX":
            add, _, more = p[3].partition("/")
            add = "" if add == "0" else add
            cond = None if p[4] == "." else re.compile("(?:" + p[4] + ")$")
            ends[add].append((p[1], "" if p[2] == "0" else p[2], cond, set(more.split(",")) if more else set()))
    return words, ends


def known(word: str, words, ends, need: str | None = None, depth: int = 0) -> bool:
    if need is None and word in words:
        return True
    if need is not None and need in words.get(word, ()):
        return True
    for i in range(len(word), 0, -1):
        for flag, cut, cond, more in ends.get(word[i:], ()):
            if need is not None and need not in more:
                continue
            stem = word[:i] + cut
            if len(stem) < 2 or cond and not cond.search(stem):
                continue
            if flag in words.get(stem, ()):
                return True
            if depth < 1 and known(stem, words, ends, flag, depth + 1):
                return True
    return False


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1])
    words, ends = load_speller(folder)
    blocked = [l.strip() for l in (ASSETS / "blocked.txt").read_text(encoding="utf-8").splitlines()]
    blocked = [low(b) for b in blocked if b and not b.startswith("#")]
    exact = {b for b in blocked if not b.endswith("*")}
    prefixes = tuple(b[:-1] for b in blocked if b.endswith("*"))
    skip = ROOT / "tool/big_list_skip.txt"
    by_hand = set(skip.read_text(encoding="utf-8").split()) if skip.exists() else set()
    why = Counter()
    dropped = []
    out = []
    count = {}
    names = []
    seen = set()
    for line in (folder / "tr_50k.txt").read_text(encoding="utf-8").splitlines():
        w = low(line.split()[0]).replace("i̇", "i")
        if w in seen:
            continue
        seen.add(w)
        count[w] = int(line.split()[1])
        if not LETTERS.fullmatch(w):
            reason = "letters"
        elif w in KEEP or w.startswith(KEEP_STARTS):
            out.append(w)
            continue
        elif RUDE.match(w) or w in exact or w.startswith(prefixes):
            reason = "offensive"
        elif w in by_hand:
            reason = "by hand"
        elif not known(w, words, ends):
            # A name ("ankara" → "Ankara"): goes in the way it is written.
            name = {"i": "İ", "ı": "I"}.get(w[0], w[0].upper()) + w[1:]
            if len(w) > 3 and w not in NOT_NAMES and known(name, words, ends):
                out.append(name)
                names.append(name)
                continue
            reason = "not in the speller"
        else:
            out.append(w)
            continue
        why[reason] += 1
        dropped.append((w, reason))
    # "simdi", "cop": subtitles typed without Turkish marks. Left in, they would pass for known
    # words and stop the keyboard from writing "şimdi", "çöp".
    best = Counter()
    for w in out:
        best[fold(w)] = max(best[fold(w)], count[low(w)])
    # Words of the hand-made list win over an unmarked lookalike much sooner.
    common = {low(w) for w in (ASSETS / "words_tr.txt").read_text(encoding="utf-8").split()}
    marked = {fold(w): w for w in common if fold(w) != w}
    lost = {
        w for w in out
        if w not in REAL and low(w) not in common
        and (best[fold(w)] >= 15 * max(1, count[low(w)])
             or marked.get(low(w)) and count.get(marked[low(w)], 0) >= 3 * count[low(w)])
    }
    out = [w for w in out if w not in lost]
    why["marks lost"] = len(lost)
    (ASSETS / "words_tr_big.txt").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    (folder / "dropped.txt").write_text("\n".join(f"{w}\t{r}" for w, r in dropped), encoding="utf-8")
    (folder / "names.txt").write_text("\n".join(names), encoding="utf-8")
    print(len(names), "names;", len(out), "words kept;", dict(why))


if __name__ == "__main__":
    main()
