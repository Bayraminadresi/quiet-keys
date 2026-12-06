"""Adds words learned on a phone to the built-in word lists.

On the phone: Settings -> Learned words -> Export. That saves Download/QuietKeys-words.txt
("word<TAB>count" per line, most used first). Then:

    adb pull /sdcard/Download/QuietKeys-words.txt
    python tool/merge_learned.py QuietKeys-words.txt            # shows what would be added
    python tool/merge_learned.py QuietKeys-words.txt --write    # adds them
    options: --min=1 (also words typed once), --skip=word1,word2 (slips or names to leave out)

The built-in lists ship to everyone, so this leaves out what is personal or unsure:
words typed only once (often slips), words written with a capital (names), words on
the offensive list, and words with digits. Read the list before using --write.
English words (plain a-z, also in no Turkish list) go to words_en.txt only with --en.
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "android/app/src/main/assets"
TR_LETTERS = set("çğıöşüÇĞİÖŞÜ")


def low(s: str) -> str:
    return s.replace("I", "ı").replace("İ", "i").lower()


def read_list(name: str) -> list[str]:
    return [w.strip() for w in (ASSETS / name).read_text(encoding="utf-8").splitlines() if w.strip()]


def blocked(word: str, exact: set[str], prefixes: list[str]) -> bool:
    w = low(word).split("'")[0].split("’")[0]
    return w in exact or any(w.startswith(p) for p in prefixes)


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    write = "--write" in sys.argv
    english = "--en" in sys.argv
    # --min=1 also takes words typed once; --skip=a,b leaves out words judged by hand (slips, names).
    min_count = next((int(a[6:]) for a in sys.argv if a.startswith("--min=")), 2)
    skip = {low(w) for a in sys.argv if a.startswith("--skip=") for w in a[7:].split(",") if w}

    tr = read_list("words_tr.txt")
    en = read_list("words_en.txt")
    known = {low(w) for w in tr} | {low(w) for w in en}
    lines = [low(l.strip()) for l in (ASSETS / "blocked.txt").read_text(encoding="utf-8").splitlines()]
    lines = [l for l in lines if l and not l.startswith("#")]
    exact = {l for l in lines if not l.endswith("*")}
    prefixes = [l[:-1] for l in lines if l.endswith("*")]

    add_tr, add_en, skipped = [], [], []
    for line in pathlib.Path(args[0]).read_text(encoding="utf-8").splitlines():
        parts = line.split("\t")
        if len(parts) != 2 or not parts[1].strip().isdigit():
            continue
        word, count = parts[0].strip(), int(parts[1])
        reason = None
        if low(word) in known:
            reason = "already listed"
        elif count < min_count:
            reason = "once"
        elif word[:1].isupper():
            reason = "capital (name?)"
        elif not all(c.isalpha() or c in "'’" for c in word) or len(word) < 2:
            reason = "not a plain word"
        elif blocked(word, exact, prefixes):
            reason = "offensive list"
        elif low(word) in skip:
            reason = "left out by hand"
        if reason:
            skipped.append((word, count, reason))
            continue
        known.add(low(word))
        if word.isascii() and english:
            add_en.append(word)
        else:
            add_tr.append(word)

    print(f"Turkish list: +{len(add_tr)}")
    for w in add_tr:
        print("  ", w)
    print(f"English list: +{len(add_en)}")
    for w in add_en:
        print("  ", w)
    left_out = [s for s in skipped if s[2] != "already listed"]
    print(f"Left out: {len(left_out)} (and {len(skipped) - len(left_out)} already listed)")
    for w, c, r in left_out:
        print(f"   {w} ({c}x): {r}")

    if write:
        for name, words in (("words_tr.txt", add_tr), ("words_en.txt", add_en)):
            if words:
                path = ASSETS / name
                text = path.read_text(encoding="utf-8")
                if not text.endswith("\n"):
                    text += "\n"
                path.write_text(text + "\n".join(words) + "\n", encoding="utf-8", newline="\n")
        print("Written.")
    else:
        print("Nothing written; add --write to add them.")


if __name__ == "__main__":
    main()
