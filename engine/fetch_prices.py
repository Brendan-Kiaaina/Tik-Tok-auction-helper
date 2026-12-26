"""Download today's Pokemon product list and prices from TCGCSV into one JSON file.

Usage: python -m engine.fetch_prices data/catalog.json
TCGCSV updates once a day, so run this at most once a day.
"""
import json
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = "https://tcgcsv.com"
POKEMON, JAPAN = 3, 85  # TCGplayer keeps Japanese products in their own category
HEADERS = {"User-Agent": "card-helper/0.1"}


def get(path):
    for attempt in range(4):
        try:
            req = urllib.request.Request(BASE + path, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except OSError:
            if attempt == 3:
                raise
            time.sleep(2 ** attempt)


def results(path):
    return json.loads(get(path))["results"]


def fetch_group(group):
    gid, category = group["groupId"], group["categoryId"]
    time.sleep(0.1)  # requested by TCGCSV
    products = results(f"/tcgplayer/{category}/{gid}/products")
    prices = {}
    for p in results(f"/tcgplayer/{category}/{gid}/prices"):
        prices.setdefault(p["productId"], {})[p["subTypeName"]] = {
            "market": p["marketPrice"], "low": p["lowPrice"]}
    out = []
    for p in products:
        ext = {e["name"]: e["value"] for e in p.get("extendedData", [])}
        number = ext.get("Number")
        out.append({
            "id": p["productId"], "name": p["name"], "set": group["name"],
            "number": number, "rarity": ext.get("Rarity"),
            "sealed": number is None and ext.get("Rarity") is None,
            "prices": prices.get(p["productId"], {}), "japanese": category == JAPAN,
        })
    return out


def main(path):
    updated = get("/last-updated.txt").decode().strip()
    groups = [g for c in (POKEMON, JAPAN) for g in results(f"/tcgplayer/{c}/groups")]
    with ThreadPoolExecutor(2) as pool:
        items = [i for g in pool.map(fetch_group, groups) for i in g]
    with open(path, "w") as f:
        json.dump({"updated": updated, "source": "TCGCSV (TCGplayer market price)",
                   "items": items}, f)
    print(f"{len(items)} products from {len(groups)} sets, prices from {updated}")


if __name__ == "__main__":
    main(sys.argv[1])
