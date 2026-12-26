"""Older boxes, tins and collections, titled the way sellers and phones mangle them.

Usage: python -m tests.old_boxes [seed]
"""
import random
import re
import sys
from collections import Counter

from engine.match import Catalog


def mangle(name, rng):
    """A seller's title: no brackets, a slip in one word, and the end cut off without a "…"."""
    t = re.sub(r"\s*\(.*?\)", "", name)
    inside = re.search(r"\[(.*?)\]", t)
    if inside and rng.random() < 0.5:  # "Premium Collection [Marnie]" as "Marnie Premium Collection"
        t = f"{inside[1]} {t.replace(inside[0], '')}"
    t = re.sub(r"[\[\]:\"]", "", t)
    words = t.split()
    k = rng.randrange(len(words))
    w = words[k]
    slip = rng.random()
    if slip < 0.25 and len(w) >= 5:
        i = rng.randrange(1, len(w) - 1)
        w = w[:i] + w[i + 1] + w[i] + w[i + 2:]
    elif slip < 0.4 and len(w) >= 3 and w.isalpha():
        i = rng.randrange(1, len(w))
        w = f"{w[:i]} {w[i:]}"
    words[k] = w
    return " ".join(words)[:35].strip()


def run(catalog, seed):
    rng = random.Random(seed)
    out, wrong, unclear = Counter(), [], []
    for item in catalog.items:
        if not item["sealed"] or item["japanese"] or not re.search(r"collection|box|tin\b|blister", item["name"], re.I) \
                or re.search(r"case|display|booster box|set of|code", item["name"], re.I):
            continue
        t = mangle(item["name"], rng)
        m = catalog.match(t)
        price = (item["low"] + item["high"]) / 2
        if m.status == "unknown":
            r = "unknown"
        elif price and 0.8 <= m.price / price <= 1.25:
            r = "right" if m.status == "matched" else "right, flagged"
        elif m.status == "check":
            r = "in the range" if price and m.low <= price <= m.high else "flagged"
        else:
            r = "wrong"
            wrong.append((t, item["name"], round(price), m.names[0], m.price))
        single = any(f"({i['set']})" in m.names[0] and not i["sealed"] and i["id"] in m.ids
                     for i in catalog.items if i["id"] in m.ids) if m.names and m.ids else False
        out["priced" if price else "no price", r] += 1
        if single:
            out["matched a single card"] += 1
            unclear.append((t, m.names[0], m.price))
    return out, wrong, unclear


if __name__ == "__main__":
    c = Catalog.load("data/catalog.json", "data/extra_prices.json")
    out, wrong, unclear = run(c, int(sys.argv[1]) if len(sys.argv) > 1 else 7)
    for k, n in sorted(out.items(), key=str):
        print(n, k)
    for w in wrong + unclear:
        print("   ", w)
