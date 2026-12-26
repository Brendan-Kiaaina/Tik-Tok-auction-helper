"""Stress test: seller-style titles made from random catalog products.

python -m tests.synthetic
These titles are invented by rules, so the score is a guide, not real-world accuracy.
"""
import random
import re
import sys
from collections import Counter

from engine.match import Catalog, norm_number

SHORT = {"Elite Trainer Box": "ETB", "Ultra-Premium Collection": "UPC", "Super-Premium Collection": "SPC",
         "Special Illustration Rare": "SIR", "Illustration Rare": "IR"}


def noisy(s, rng):
    """One look-alike letter swap, the usual kind of text-reading slip."""
    swaps = {"O": "0", "I": "l", "S": "5", "B": "8"}
    spots = [i for i, c in enumerate(s) if c in swaps]
    i = rng.choice(spots) if spots else None
    return s if i is None else s[:i] + swaps[s[i]] + s[i + 1:]


def title(item, rng):
    name = re.sub(r"\s*-\s*\S*\d+(/\S+)?", "", item["name"])
    name = re.sub(r"\s*\((?!Series).*?\)", "", name)
    set_name = item["set"].split(": ")[-1]
    if item["sealed"]:
        t = re.sub(r"[\[\]]", "", name)
        for a, b in SHORT.items():
            if rng.random() < 0.4:
                t = t.replace(a, b)
        if rng.random() < 0.2:
            t = f"{rng.randint(2, 5)}X {t}"
    else:
        t = f"{name} #{norm_number(item['number'])}"
        if rng.random() < 0.5:
            t = f"{name} {set_name} #{norm_number(item['number'])}"
    if item["japanese"]:
        t = "JP " + t
    t = t.upper()
    return t if len(t) <= 34 else t[:32].rstrip() + "…"


def run(catalog, noise, seed, n=400):
    rng = random.Random(seed)
    pick = [i for i in catalog.items if i["prices"] and i["low"] >= 15 and (i["sealed"] or i["number"])
            and not re.search(r"case|display|code|lot|set of", i["name"], re.I)
            and i["set"] not in ("Jumbo Cards", "World Championship Decks")]
    singles = rng.sample([i for i in pick if not i["sealed"]], n // 2)
    sealed = rng.sample([i for i in pick if i["sealed"]], n // 2)
    out, wrong = {"single": Counter(), "sealed": Counter()}, []
    flags = []
    for item in singles + sealed:
        t = title(item, rng)
        m = catalog.match(noisy(t, rng) if noise else t)
        times = int(t.split("X ")[0]) if re.match(r"\dX ", t) else 1
        true = (item["low"] + item["high"]) / 2 * times
        if m.status != "matched":
            r = "flagged"
            flags.append((t, item["name"], round(true), m.status, m.why[:70]))
        elif item["id"] in m.ids or 0.8 <= m.price / true <= 1.25:
            r = "right"
        else:
            r = "wrong"
            wrong.append((t, item["name"], item["set"], round(true), m.names[0], m.price))
        out["sealed" if item["sealed"] else "single"][r] += 1
    return out, wrong, flags


if __name__ == "__main__":
    c = Catalog.load("data/catalog.json", "data/extra_prices.json")
    for noise in (False, True):
        out, wrong, flags = run(c, noise, seed=int(sys.argv[1]) if len(sys.argv) > 1 else 7)
        print("with reading slips" if noise else "clean text", {k: dict(v) for k, v in out.items()})
        for w in wrong + (flags[::4] if len(sys.argv) > 2 else []):
            print("   ", w)
