import datetime
import json
import pathlib
import random

import pytest

from engine.match import Catalog
from engine.parse import Prize, complete, join_sold, parse_frame, parse_sold, stitch, total_available
from engine.value import Slot, advise, headline, likely_close, mean, moment, rate, slots
from tests.recordings import AUCTION_B, AUCTION_A, AUCTION_A_LATE, PHONE, PHONE_2, PHONE_4, PHONE_5, PHONE_6, PHONE_7, PHONE_8, PHONE_9, PHONE_10, PHONE_11, PHONE_12, AUCTION_C

DATA = pathlib.Path(__file__).parent.parent / "data"
SNAPSHOT = datetime.date(2026, 12, 22)


@pytest.fixture(scope="session")
def catalog():
    """Prices are not in the repository, and these tests check exact ones, so they need one day's list."""
    day = SNAPSHOT.isoformat()
    file = DATA / "catalog.json"
    if not file.exists() or not json.loads(file.read_text())["updated"].startswith(day):
        pytest.skip(f"needs the price list of {day}, which can't be shared")
    return Catalog.load(DATA / "catalog.json", DATA / "extra_prices.json", SNAPSHOT + datetime.timedelta(1))


def frames(auction, height=5, step=2):
    """Lines as a phone would read them while the list scrolls."""
    rows = auction["rows"]
    for top in range(0, len(rows) - height + step, step):
        yield [f"Available {auction['available']}", "Sold 138"] + [
            line for t, n, s, _ in rows[top:top + height] for line in
            (f"💎💎{t}💎💎", f"{n} left. Probability: {100 * n / auction['available']:.2f}%, ${s} shipping")]


@pytest.mark.parametrize("auction", [AUCTION_A, AUCTION_B])
def test_scrolling_the_list_finds_every_prize_once(auction):
    lines = list(frames(auction))
    rows = stitch(parse_frame(f) for f in lines)
    assert [(r.title, r.left) for r in rows] == [(t, n) for t, n, _, _ in auction["rows"]]
    assert complete(rows, total_available(lines[0]))


def test_a_missed_row_is_noticed():
    rows = stitch(parse_frame(f) for f in frames(AUCTION_A))
    assert not complete(rows[:-1], 222)


def test_scrolling_back_up_adds_nothing():
    f = [parse_frame(x) for x in frames(AUCTION_A)]
    assert stitch(f + f[::-1]) == stitch(f)


def phone_frames():
    for frame in PHONE["frames"]:
        lines = [f"Available {PHONE['available']}"]
        for item in frame:
            code, title = item if isinstance(item, tuple) else (item, None)
            name, left, shipping = PHONE["rows"][code]
            lines += [title or name, f"{left} left. Probability: {100 * left / 250:g}%, ${shipping} shipping"]
        yield parse_frame(lines)


def test_phone_recording_counts_every_prize_once():
    f = list(phone_frames())
    assert sum(r.left for x in f for r in x) == 1969  # what the first version reported
    rows = stitch(f, 250)
    assert [(r.title, r.left, r.shipping) for r in rows] == list(PHONE["rows"].values())


def test_prizes_with_the_same_numbers_stay_apart():
    a, b, c = (Prize(f"{n} Terastal Gathering Coin Set", 20, 8, 3.99) for n in ("Vaporeon", "Leafeon", "Flareon"))
    assert stitch([[a, c], [a, b, c], [b, c]], 250) == [a, b, c]


def test_a_misread_count_is_dropped():
    good, bad = Prize("Gem 6 Pack", 31, 21.67, 6.62), Prize("Gem 6 Pack", 311, 21.67, 6.62)
    assert stitch([[good], [bad]], 143) == [good]


def test_half_visible_rows_are_ignored():
    assert parse_frame(["1 left. Probability: 0.45%, $7.99 shipping", "DESTINED RIVALS"]) == []


@pytest.mark.parametrize("title,expected", [(r[0], r[3]) for a in (AUCTION_A, AUCTION_B, AUCTION_C, AUCTION_A_LATE, PHONE_2, PHONE_4, PHONE_5, PHONE_6, PHONE_8) for r in a["rows"]])
def test_recorded_titles(catalog, title, expected):
    m = catalog.match(title)
    if expected is None:
        assert m.status != "matched", m
    else:
        # The price may be in doubt, but not which product it is.
        assert not any(w in m.why for w in ("versions fit", "cut off", "No card number", "not a close match")), m
        names = " | ".join(m.names)
        assert all(e in names for e in expected), m


@pytest.mark.parametrize("name", ["Vaporeon", "Leafeon", "Flareon"])
def test_coin_sets_from_the_first_phone_test(catalog, name):
    m = catalog.match(f"{name} Terastal Gathering Coin Set")
    assert m.status == "check" and "asking price" in m.why and m.names == [f"{name} Terastal Gathering Coin Set (Chinese CSV9.5C)"]


def test_a_missing_price_means_no_firm_rating():
    pool = [Slot("a", 9, 10, 10, 10, 5), Slot("?", 1, 0, 0, 0, 5, "unknown")]
    lines = headline(rate(pool, 20))
    assert lines == ("Unknown: ? has no price", "Average prize at least $9, total cost $25", "Good only if it is worth about $135 each",
                     "No past sales read, so this uses the $20 next bid. Open Sold")
    assert headline(rate(pool, 4))[0] == "Good: at least 100¢ back per $1 spent".replace("Good", "Great")


def test_sources_are_named_and_big_gaps_flagged(catalog):
    bundle, box = catalog.match("151 Booster Bundle"), catalog.match("Delta Reign Booster Box")
    assert bundle.source.startswith("TCGplayer") and bundle.other["source"].startswith("eBay")
    assert bundle.status == "check" and bundle.price > 1.2 * bundle.other["price"]
    assert box.status == "matched" and box.other


def test_another_volume_is_never_used(catalog):
    assert catalog.match("Gem 9 Booster Pack").status == "unknown"


def test_graded_card_never_uses_the_raw_price(catalog):
    raw, graded = catalog.match("GIRATINA VSTAR GG69"), catalog.match("PSA 10 GIRATINA VSTAR GG69")
    assert graded.price > 1.5 * raw.price
    assert catalog.match("PSA 9 GIRATINA VSTAR GG69").status == "unknown"


def test_break_even_bid_gives_an_average_result_of_zero():
    pool = [Slot("a", 1, 300, 300, 300, 5), Slot("b", 19, 20, 20, 20, 5)]
    bid = advise(pool, 0, tax=0.08).break_even_bid
    assert abs(advise(pool, bid, tax=0.08).average_result) < 0.02


def test_waiting_does_not_help_on_average():
    prices = [1000, 200] + [5] * 48
    rng = random.Random(1)
    after = []
    for _ in range(40000):
        rest = prices[:]
        for x in rng.sample(prices, 10):
            rest.remove(x)
        after.append(sum(rest) / len(rest))
    assert sum(after) / len(after) == pytest.approx(sum(prices) / 50, rel=0.02)


def test_cheap_prizes_leaving_makes_a_better_moment():
    pool = [Slot("big", 1, 500, 500, 500, 5), Slot("pack", 50, 5, 5, 5, 5)]
    good = moment(pool, [Slot("pack", 50, 5, 5, 5, 5)])
    assert good.change > 0 and good.better_than > 0.5
    bad = moment([pool[1]], [pool[0]])
    assert bad.change < 0 and bad.better_than < 0.5


def pool_of(auction, catalog):
    n = auction["available"]
    return slots([Prize(t, k, 100 * k / n, s) for t, k, s, _ in auction["rows"]], catalog)


def test_recorded_counts_add_up():
    for a in (AUCTION_A, AUCTION_B, AUCTION_C, AUCTION_A_LATE, PHONE_2, PHONE_4):
        assert sum(r[1] for r in a["rows"]) == a["available"]


def test_sold_tab_is_read_without_buyer_names():
    lines = ["Available 142", "Sold 258", "Hydreigon ex169/086", "$13.00", "ab******",
             "$11.00", "Zorvex Singles Pack", "cd******", "ab******", "Gem 6 Pack $9.00"]
    rows = parse_sold(lines)
    assert rows == [("Hydreigon ex169/086", 13), ("Zorvex Singles Pack", 11), ("Gem 6 Pack", 9)]
    assert join_sold(rows, rows[1:] + [("Gem 6 Pack", 7.0)]) == rows + [("Gem 6 Pack", 7.0)]
    assert join_sold(rows, [("Eevee", 1.0)]) == rows  # no overlap, so its place is not known


def test_rating_uses_the_likely_close_and_shipping():
    pool = [Slot("a", 1, 15, 15, 15, 6)]
    cheap_start = rate(pool, 1)
    assert (cheap_start.band, round(cheap_start.back_per_dollar, 2)) == ("Great", 2.14)
    real = rate(pool, 1, closes=[11, 10, 12, 11])
    assert real.price == 11 and real.band == "So-so"
    assert real.good_up_to == pytest.approx(15 / 0.9 - 6)
    assert rate(pool, 14, closes=[11, 10, 12, 11]).price == 14  # bidding has passed the usual close


def test_tax_is_on_the_bid_only():
    pool = [Slot("a", 1, 60, 60, 60, 5.59)]
    r = rate(pool, 40, tax=0.08)
    assert 60 - r.average_result == pytest.approx(48.79)
    assert rate(pool, r.good_up_to, tax=0.08).back_per_dollar == pytest.approx(0.9)


def test_same_value_per_dollar_rates_the_same_at_any_size():
    small, big = [Slot("a", 1, 9, 9, 9, 5)], [Slot("a", 1, 90, 90, 90, 5)]
    assert rate(small, 5).band == rate(big, 95).band == "Good"


def test_a_mystery_prize_makes_a_low_rating_unclear(catalog):
    r = rate(pool_of(AUCTION_C, catalog), 1, AUCTION_C["closes"])
    assert r.band == "Unknown" and r.unpriced == pytest.approx(65 / 143)


def test_recent_sales_predict_the_next_price():
    prices = AUCTION_C["closes"][::-1]
    miss = [abs(prices[i] - likely_close(prices[:i][::-1])[0]) for i in range(8, len(prices))]
    assert sum(miss) / len(miss) < 2


def test_unknown_prizes_count_as_nothing(catalog):
    pool = slots([Prize("ZZZZ QQQQ", 1, 50, 5), Prize("CHAOS RISING BOOSTER BUNDLE", 1, 50, 5)], catalog)
    assert mean(pool) == pytest.approx(pool[1].price / 2)
    assert advise(pool, 10).unpriced == 1


def test_unsure_prices_that_change_the_rating_make_it_unsure():
    doubt = Slot("a", 1, 10, 8, 16, 5, "check")
    r = rate([doubt], 6)
    assert r.band == "Unsure" and r.ends == ("Poor", "Great")
    assert headline(r)[:3] == ("Unsure: 73–145¢ back per $1 spent", "Average prize $8–16, total cost $11",
                               "Poor to Great. No surely good bid right now (lowest is $6)")
    assert rate([doubt], 40).band == "Poor"  # poor at both ends


def test_old_prices_and_dear_listings_are_unsure():
    item = {"id": 1, "name": "Chaos Rising Booster Bundle", "set": "Chaos Rising", "rarity": None, "number": None,
            "sealed": True, "prices": {"Normal": {"market": 20, "low": 18}}}
    dear = {**item, "prices": {"Normal": {"market": 20, "low": 30}}}
    plain = [{**item, "id": n, "name": f"Pokemon {n} Tin", "set": "Other"} for n in range(2, 9)]

    def match(i, day):
        return Catalog([i, *plain], updated="2026-12-01", today=datetime.date(2026, 12, day)).match("Chaos Rising Booster Bundle")
    assert match(item, 10).status == "matched"
    old, listed = match(item, 20), match(dear, 10)
    assert (old.why, old.low, old.high) == ("Price is from 2026-12-01", 15, 25)
    assert (listed.why, listed.high) == ("Cheapest for sale is $30", 30)


def test_japanese_products(catalog):
    named, plain = catalog.match("Eevee Heros Booster Box JP"), catalog.match("Eevee Heroes Booster Box")
    assert named.names == plain.names == ["Eevee Heroes Booster Box (S6a: Eevee Heroes)"]
    assert named.price > 500 and "Only a Japanese version" in plain.why
    english, japanese = catalog.match("30th Celebration Booster Pack"), catalog.match("30th Celebration Booster Pack JP")
    assert english.names != japanese.names


def test_another_version_is_not_a_firm_price(catalog):
    m = catalog.match("Unbroken Bonds Sleeve Pack")  # the sleeved pack has no market price
    assert m.status == "check" and "sleeved" in m.why and m.low < m.price < m.high


def test_the_usual_close_says_what_it_rests_on():
    pool = [Slot("a", 1, 15, 15, 15, 6)]
    assert headline(rate(pool, 1, [11, 10, 12]))[3] == "Usual close $11, from 3 sales, a rough guess"
    assert headline(rate(pool, 1, [11] * 9))[3] == "Usual close $11, from 8 sales"
    assert headline(rate(pool, 14, [11] * 9))[3] == "Uses the $14 next bid, above the usual close"


def test_chance_of_a_prize_worth_its_cost(catalog):
    r = rate(pool_of(PHONE_6, catalog), 35, PHONE_6["closes"], tax=0.08)
    assert r.chance_low == r.chance_high == pytest.approx(9 / 77)
    unknown = [Slot("a", 9, 5, 5, 5, 5), Slot("?", 1, 0, 0, 0, 5, "unknown")]
    assert (rate(unknown, 20).chance_low, rate(unknown, 20).chance_high) == (0, 0.1)


def test_only_a_bid_that_can_be_placed_is_named():
    pool = [Slot("a", 1, 25, 25, 25, 5)]  # Good up to $22
    assert headline(rate(pool, 1, [35] * 8))[2] == "Bid up to $22"
    assert headline(rate(pool, 22, [35] * 8))[2] == "Bid up to $22"
    assert headline(rate(pool, 35, [35] * 8))[2] == "No good bid right now (lowest is $35)"


@pytest.mark.parametrize("title,expected", [(r[0], r[3][0]) for r in PHONE_7["rows"]])
def test_seventh_phone_auction(catalog, title, expected):
    m = catalog.match(title)
    assert expected in m.names[0] and m.low >= 1 and m.price >= 1, m


def test_a_box_is_never_a_single_card(catalog):
    for title in ("Blastoise VMAX Premium Collection", "Champion's Path Marnie Premium Coll", "Umbreon ETB", "Mew V Box",
                  "Greninja Tin", "Pikachu Bundle", "Zekrom Box"):
        m = catalog.match(title)
        sealed = {i["id"] for i in catalog.items if i["sealed"]}
        assert set(m.ids) <= sealed, m


def test_a_mystery_pack_gets_a_stated_range_not_a_guess(catalog):
    m = catalog.match("2x Random Pack (CN/KR)")
    assert (m.status, m.low, m.high) == ("check", 2, 20) and "assumed" in m.why
    assert catalog.match("Zorvex Singles Pack").status == "unknown"


def test_a_product_nobody_has_a_price_for_is_not_given_another(catalog):
    assert catalog.match("Dragonite Dragons Tin").why.startswith("TCGplayer has no price for")


def test_older_boxes_with_mangled_titles(catalog):
    from tests.old_boxes import run
    out, _, _ = run(catalog, 7)
    priced = {k[1]: n for k, n in out.items() if k[0] == "priced"}
    total = sum(priced.values())
    assert (priced["right"] + priced["right, flagged"]) / total > 0.85 and priced["wrong"] / total < 0.02


def test_slightly_flawed_boxes_are_ten_percent_off(catalog):
    mint = catalog.match("30th Celebration UPC [Day]")
    for title in ("30th Celebration UPC [Day] (Imperfec…", "30th Celebration UPC [Day] (Imp", "Dented 30th Celebration UPC [Day]",
                  "30th Celebration UPC [Day] (box has minor dent)"):
        m = catalog.match(title)
        assert m.names == mint.names and m.status == "matched" and "10%" in m.why, m
        assert m.price == m.low == m.high == pytest.approx(0.9 * mint.price, abs=0.01)
    unsure = catalog.match("Imperfect 151 Booster Bundle")  # the two sources still disagree
    assert unsure.status == "check" and "10%" in unsure.why and "eBay" in unsure.why


@pytest.mark.parametrize("words,off", [("(DAMAGED)", 15), ("(DAM", 15), ("(crushed)", 15), ("with a hole", 15), ("(SLIGHT CORNER D", 10), ("(corner ding)", 10),
                                       ("SLIGHT CORNER DAMAGE", 10), ("(light wear)", 10), ("(Minor box flaws)", 10), ("(slight damage)", 10)])
def test_flawed_boxes_are_ten_or_fifteen_percent_off(catalog, words, off):
    mint, m = catalog.match("Chaos Rising ETB"), catalog.match(f"Chaos Rising ETB {words}")
    assert m.names == mint.names and m.status == "matched" and f"{off}% taken off" in m.why
    assert m.price == m.low == m.high == pytest.approx(mint.price * (100 - off) / 100, abs=0.01)


def test_unknown_notes_are_set_aside(catalog):
    m = catalog.match("151 POSTER COLLECTION (WONKY TOP LID")
    assert m.names == catalog.match("151 Poster Collection").names and m.status == "check" and "wonky" in m.why
    assert catalog.match("Chaos Rising Booster Box (KR)").status == "unknown"  # a language is not a flaw


def test_opened_boxes_and_flawed_cards_are_unsure(catalog):
    assert catalog.match("Opened Chaos Rising ETB").low < 10
    assert catalog.match("Imperfect Pikachu 173/165").status == "check"  # condition matters more on a single card
    assert "Title says" not in catalog.match("Damage Pump 156/196").why


def test_eighth_phone_auction(catalog):
    etb = catalog.match("30th Anniversary ETB")
    assert etb.status == "matched" and etb.price == catalog.match("30th Celebration ETB").price
    r = rate(pool_of(PHONE_8, catalog), 35, PHONE_8["closes"], tax=0.08)
    assert r.band == "Poor" and r.back_high < 0.65


# An auction with free shipping, which an early version could not read.
FREE = [("HALF CASE OF INFERNO X -400 (KR)PACKS", 2, "Inferno X Booster Pack"), ("(ETB) DESTINED RIVALS", 3, "Destined Rivals Elite Trainer Box"),
        ("(ETB) PERFECT ORDER (SLIGHT TEAR))", 3, "Perfect Order Elite Trainer Box"),
        ("(ETB) PRISMATIC (SMALL TEAR)", 2, "Prismatic Evolutions Elite Trainer Box"),
        ("(ETB) PHANTASMAL FLAMES (SLIGHT TEAR))", 5, "Phantasmal Flames Elite Trainer Box"),
        ("(ETB) ASCENDED HEROES (SMALL TEAR))", 2, "Ascended Heroes Elite Trainer Box")]


def test_free_shipping_is_read_as_zero():
    lines = [x for t, n, _ in FREE for x in (t, f"{n} left. Probability: {int(10000 * n / 382) / 100:.2f}%, Free shipping")]
    rows = parse_frame(lines)
    assert [(r.left, r.shipping) for r in rows] == [(n, 0) for _, n, _ in FREE]


@pytest.mark.parametrize("title,_,name", FREE)
def test_free_shipping_auction_prices(catalog, title, _, name):
    m = catalog.match(title)
    if "KR" in title:
        assert "400 packs" in m.why and m.names == ["Inferno X Booster Pack (Korean Inferno X)"]
        assert 480 < m.low < m.high < 645  # $1.23 to $1.60 a pack, going by box prices
    else:
        assert m.status == "matched" and m.names[0].startswith(name + " (")
        full = catalog.match(name).price
        assert m.price == pytest.approx(full * (0.9 if "TEAR" in title else 1), abs=0.01)


def test_korean_products_are_not_priced_as_others(catalog):
    box, other = catalog.match("Korean Inferno X Booster Box"), catalog.match("Inferno X Booster Box")
    assert box.names == ["Inferno X Booster Box (Korean Inferno X)"] and other.names == ["Inferno X Booster Box (M2: Inferno X)"]
    assert "Korean" not in catalog.match("Mega Brave Pack").names[0]
    for title in ("Korean Chaos Rising Booster Box", "KR Pikachu 173/165"):
        assert catalog.match(title).status == "unknown"
    assert catalog.match("1x Random Pack (CN/KR)").names == ["Mystery pack"]


def test_look_alike_letters(catalog):
    for title in ("З0ТH Celebration ETB", "3OTH CELEBRATION ETB"):
        assert catalog.match(title).names == catalog.match("30th Celebration ETB").names
    m = catalog.match("З0ТH Celebration ULTRA PREMIUM COLLECTI")  # does not say Day or Night
    assert len(m.names) == 2 and m.low < 330 < 340 < m.high


def test_sp_collection(catalog):
    m, sure = catalog.match("PRISMATIC SP COLLECTION"), catalog.match("Prismatic Evolutions SPC")
    assert (m.names, m.low, m.high) == (sure.names, sure.low, sure.high)  # seen on the seller's display
    assert '"SP" taken to mean' in catalog.match("Lost Origin SP Collection").why  # a guess for other sets


def test_ninth_phone_auction(catalog):
    for title, _, _, want in PHONE_9["rows"]:
        assert catalog.match(title).names[0].startswith(want[0]), title
    r = rate(pool_of(PHONE_9, catalog), 21, PHONE_9["closes"], tax=0.08)
    assert r.missing == [] and r.ends == ("Poor", "So-so") and r.back_high < 0.85


@pytest.mark.parametrize("title", ["Gem V4 Pack", "Gem V.4 Pack", "GEM V 4 PACK", "Gem Vol4 Pack", "Gem Volume 4 Pack", "Gem #4 Pack",
                                   "Gem Pack #4", "GEM4 PACK", "Gem 4 Pack", "Gem Pack V4"])
def test_ways_to_write_gem_4(catalog, title):
    assert catalog.match(title).names == ["Gem Pack Vol 4 Booster Pack (Chinese Gem Pack)"]


def test_tenth_phone_auction(catalog):
    for title, _, _, want in PHONE_10["rows"]:
        assert catalog.match(title).names[0].startswith(want[0]), title
    center = catalog.match("PKC} Fusion Strike Elite Trainer Box")
    assert center.status == "check" and "Pokemon Center" in center.why and center.low < 300 < 440 < center.high
    r = rate(pool_of(PHONE_10, catalog), 40, PHONE_10["closes"], tax=0.08)
    assert r.missing == [] and 0.85 < r.back_low < r.back_high < 1


def test_left_can_be_misread():
    assert [r.left for r in parse_frame(["Gem V4 Pack", "56 lcft. Probability: 39.16%, $3.99 shipping"])] == [56]


def test_shipping_read_on_its_own_line():
    a, b = "128 left. Probability: 29.29%", "10 left. Probability: 2.28%,"
    want = [("Gem V4 Pack", 128, 3.99), ("Night 30th Celebration UPC", 10, 7.74)]
    after = ["Gem V4 Pack", a, "$3.99 shipping", "Night 30th Celebration UPC", b, "$7.74 shipping"]
    before = ["Gem V4 Pack", "$3.99 shipping", a, "Night 30th Celebration UPC", "$7.74 shipping", b]
    for lines in (after, before):
        assert [(r.title, r.left, r.shipping) for r in parse_frame(lines)] == want
    # No shipping text: left out, not counted as free, and the next row keeps its own title.
    assert [r.title for r in parse_frame(["Gem V4 Pack", a, "Eevee 188/167", "1 left. Probability: 0.22%, Free shipping"])] == ["Eevee 188/167"]


def test_eleventh_phone_auction(catalog):
    for title, _, _, want in PHONE_11["rows"]:
        assert catalog.match(title).names[0].startswith(want[0]), title
    case = catalog.match("HALF CASE OF SEALED HEAT WAVE KR - 450")
    assert "450 packs" in case.why and 600 < case.low < case.high < 700  # 450 is the pack count
    assert catalog.match("CASE OF SCARLET VIOLET - 151").names[0].startswith("151")  # a set, not 151 packs
    r = rate(pool_of(PHONE_11, catalog), 15, PHONE_11["closes"], tax=0.08)
    assert r.missing == [] and 0.75 < r.back_low < r.back_high < 1


def test_percentage_without_its_point():
    assert [(r.left, r.probability) for r in parse_frame(["MEGA BRAVE KR PACK", "101 left. Probability: 29 02%, Free shipping"])] == [(101, 29.02)]


def test_twelfth_phone_auction(catalog):
    for title, _, _, want in PHONE_12["rows"]:
        assert catalog.match(title).names[0].startswith(want[0]), title
    for title, note in (("O MEW EX #232", 'stray "O"'), ("SEALED UMBREON EX 30TH UPC PROM", "promo card")):
        m = catalog.match(title)
        assert m.status == "check" and note in m.why
    assert catalog.match("PSA 9 GOLD STAR MEW #101").status == "unknown"  # another grade is another price
    assert "Ultra-Premium" in catalog.match("30TH CELEBRATION UPC").names[0]
    r = rate(pool_of(PHONE_12, catalog), 39, PHONE_12["closes"], tax=0.08)
    assert r.missing == [] and r.ends == ("Poor", "So-so")
