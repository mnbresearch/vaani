#!/usr/bin/env python3
"""Word error rate of Vaani's engine on sentences spoken by macOS voices.

Synthetic speech is cleaner than a real person in a real room, so treat the
result as a lower bound on error, not a promise. Run: python3 bench/run.py
"""
import csv, os, re, subprocess, sys, tempfile, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, ".build", "release", "Vaani")
if not os.path.exists(BIN):
    BIN = os.path.join(ROOT, ".build", "debug", "Vaani")

NUM = {"zero":"0","one":"1","two":"2","three":"3","four":"4","five":"5","six":"6","seven":"7",
       "eight":"8","nine":"9","ten":"10","twelve":"12","thirty":"30","percent":"%","दस":"10"}

def words(s):
    s = unicodedata.normalize("NFC", s.lower()).replace("%", " % ")
    s = s.replace("ं", "ँ")            # chandrabindu/anusvara spelling variants
    s = re.sub(r"(\d+):(\d+)", r"\1 \2", s)
    toks = re.findall(r"[\w\u0900-\u097F%']+", s)
    return [NUM.get(t, t) for t in toks if t not in ("am", "pm")]

def wer(ref, hyp):
    r, h = words(ref), words(hyp)
    d = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        prev, d[0] = d[0], i
        for j in range(1, len(h) + 1):
            cur = d[j]
            d[j] = min(d[j] + 1, d[j-1] + 1, prev + (r[i-1] != h[j-1]))
            prev = cur
    return d[len(h)], len(r)

def main():
    rows = list(csv.reader(open(os.path.join(ROOT, "bench", "sentences.tsv"), encoding="utf-8"), delimiter="\t"))
    totals = {}
    with tempfile.TemporaryDirectory() as tmp:
        for i, (locale, voice, ref) in enumerate(rows):
            wav = os.path.join(tmp, f"{i}.aiff")
            subprocess.run(["say", "-v", voice, "-o", wav, ref], check=True)
            out = subprocess.run([BIN, "transcribe", wav, locale], capture_output=True, text=True).stdout
            hyp = next((l[5:] for l in out.splitlines() if l.startswith("raw: ")), "")
            e, n = wer(ref, hyp)
            t = totals.setdefault(locale, [0, 0, 0])
            t[0] += e; t[1] += n; t[2] += 1
            mark = "ok " if e == 0 else f"{e}x "
            print(f"{mark}[{locale}] {ref}\n     -> {hyp}")
    print("\nlocale  sentences  words  word error rate")
    for loc, (e, n, c) in totals.items():
        print(f"{loc:7} {c:9} {n:6}  {100*e/n:5.1f}%")
    return 0

if __name__ == "__main__":
    sys.exit(main())
