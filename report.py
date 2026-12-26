"""Print the rating for every recorded auction: python report.py"""
from engine.match import Catalog
from engine.parse import Prize
from engine.value import headline, likely_close, moment, rate, slots
from tests.recordings import AUCTION_B, AUCTION_A, AUCTION_A_LATE, AUCTION_C

catalog = Catalog.load("data/catalog.json", "data/extra_prices.json")
for name, a in (("Auction A", AUCTION_A), ("Auction A, 14 left", AUCTION_A_LATE), ("Auction B", AUCTION_B), ("Auction C", AUCTION_C)):
    n = a["available"]
    pool = slots([Prize(t, k, 100 * k / n, s) for t, k, s, _ in a["rows"]], catalog)
    sold = slots([Prize(t, k, 0, 0) for t, k in a.get("sold", [])], catalog)
    r = rate(pool, a["bid"], a.get("closes", ()))
    print(name, *headline(r), likely_close(a.get("closes", ())), r, moment(pool, sold), sep="\n  ")
