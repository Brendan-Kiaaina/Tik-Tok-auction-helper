"""Write the price list the iPhone app uses, with the slow word splitting already done.

Usage: python -m engine.export_app ios/AuctionHelper/prices.json
"""
import json
import re
import sys

from engine.fetch_prices import JAPAN, POKEMON, results
from engine.match import ODD_SETS, SPECIES, Catalog


def main(path):
    c = Catalog.load("data/catalog.json", "data/extra_prices.json")
    # A set's page on TCGCSV, such as "85/23637"
    pages = {(g["name"], c == JAPAN): f"{c}/{g['groupId']}" for c in (POKEMON, JAPAN)
             for g in results(f"/tcgplayer/{c}/groups")}
    items = [{
        "id": i["id"] if isinstance(i["id"], int) else None,  # None: entered by hand, never refreshed
        "name": i["name"], "set": i["set"], "low": i["low"], "high": i["high"], "sealed": i["sealed"],
        "number": i["num"], "grade": i.get("grade"), "type": i["type"], "words": sorted(i["name_tok"]),
        "more": sorted(i["all_tok"] - i["name_tok"]), "promo": i["rarity"] == "Promo",
        "odd": i["set"] in ODD_SETS and not i["sealed"],
        **{k: i[k] for k in ("other", "asking", "estimate", "listing", "japanese", "korean", "bulk", "often") if i.get(k)},
        # The app dates TCGplayer prices itself, as it refreshes them.
        **({} if isinstance(i["id"], int) else {"date": i["date"]}),
        **({} if i["source"] == "TCGplayer market price" else {"source": i["source"]}),
        "multi": bool(re.search(r"set of|set \[|\d-pack", i["name"], re.I)),
    } for i in c.items]
    updated = json.load(open("data/catalog.json"))["updated"]
    with open(path, "w") as f:
        json.dump({"updated": updated, "groups": sorted(pages[s] for s in {(i["set"], i["japanese"]) for i in c.items} & pages.keys()),
                   "items": items, "vocab": c.vocab, "species": sorted(SPECIES)}, f, separators=(",", ":"), ensure_ascii=False)
    print(f"{len(items)} products, prices from {updated}")


if __name__ == "__main__":
    main(sys.argv[1])
