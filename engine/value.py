"""What a bid is worth now, and how good this moment is.

Drawing without replacement means the pool really does change: every cheap prize
that leaves makes the rest better, and every big one that leaves makes it worse.
The next draw is random, so if you will bet no matter what, waiting does not help on
average: small frequent gains are balanced by rare big drops. What does help is being
choosy: bet only when the average cost is within your limit, and walk away otherwise.
"""
import random
import statistics
from dataclasses import dataclass


@dataclass
class Slot:
    title: str
    left: int
    price: float
    low: float
    high: float
    shipping: float
    status: str = "matched"


def slots(rows, catalog):
    out = []
    for r in rows:
        m = catalog.match(r.title)
        # An unknown prize counts as $0, so doubt never makes a bet look better.
        out.append(Slot(r.title, r.left, m.price or 0, m.low or 0, m.high or 0, r.shipping, m.status))
    return out


def mean(pool, field="price"):
    return sum(s.left * getattr(s, field) for s in pool) / sum(s.left for s in pool)


def total_cost(bid, shipping, tax):
    """Tax is on the bid only: TikTok charges none on shipping, going by one order."""
    return bid * (1 + tax) + shipping


@dataclass
class Advice:
    bid: float
    cost: float               # bid, average shipping and tax
    worth: float              # average prize value
    worth_low: float
    worth_high: float
    average_result: float     # worth minus cost; negative is what a bet costs on average
    back_per_dollar: float
    break_even_bid: float
    chance_worth_more: float  # chance that the prize is worth more than you paid
    unpriced: int
    ask: list                 # titles worth tapping, biggest effect first


def advise(pool, bid, tax=0.0, matters=0.50):
    n = sum(s.left for s in pool)
    ship, worth = mean(pool, "shipping"), mean(pool)
    cost = total_cost(bid, ship, tax)
    won = sum(s.left for s in pool if s.price > total_cost(bid, s.shipping, tax))
    # Value of information: only ask about a prize if its answer could move the average.
    effect = sorted(((s.left * (s.high - s.low) / n, s.title) for s in pool if s.status == "check"), reverse=True)
    ask = [t for e, t in effect if e >= matters] + [s.title for s in pool if s.status == "unknown"]
    return Advice(bid, round(cost, 2), round(worth, 2), round(mean(pool, "low"), 2),
                  round(mean(pool, "high"), 2), round(worth - cost, 2), round(worth / cost, 2),
                  max(0, round((worth - ship) / (1 + tax), 2)), won / n,
                  sum(s.left for s in pool if s.status == "unknown"), ask)


BANDS = [(1.00, "Great"), (0.90, "Good"), (0.75, "So-so"), (0, "Poor")]
RECENT = 8  # past sales used for the likely closing price; tested in tests/test_engine.py


def likely_close(closes, bid=0):
    """(estimate, low, high) from winning bids, newest first. It can't be under the next bid.

    The low to high range held the middle half of recent sales.
    """
    recent = sorted(closes[:RECENT])
    if not recent:
        return None
    cut = len(recent) // 4
    return tuple(max(bid, x) for x in (statistics.median(recent), recent[cut], recent[-1 - cut]))


@dataclass
class Rating:
    band: str                    # Great, Good, So-so, Poor, Unsure or Unknown
    ends: tuple                  # the bands if every unsure price is at its low end, and at its high end
    price: float                 # the bid it is rated at
    next_bid: float              # the lowest bid that can be placed now
    sales: int                   # past sales behind that price; 0 means it is only the next bid
    above_usual: bool            # the next bid has already passed the usual close
    cost: float                  # bid, tax and average shipping
    worth_low: float             # average prize value, with unsure prices at their low ends
    worth_high: float
    chance_low: float            # chance of a prize worth at least the bid, tax and its own shipping
    chance_high: float
    back_per_dollar: float       # average prize value for each $1 of bid, shipping and tax
    back_low: float
    back_high: float
    average_result: float
    good_up_to: float            # highest bid that still rates Good at the low end; 0 means none does
    unpriced: float              # share of the prizes left that have no known price
    unpriced_worth_needed: float # what those must average for this price to rate Good
    missing: list                # their titles, most prizes first


def rate(pool, bid, closes=(), tax=0.0):
    """Rate an auction at the price it is likely to close at, so $1 and $60 starts compare fairly.

    The rating is Unsure when the doubtful prices could move it to another band. A prize
    without a price counts as $0. One expensive box can change everything, so the rating is
    Unknown while any price is missing, unless the rest already rates Good.
    """
    close = likely_close(closes, bid)
    price = close[0] if close else bid
    left = sum(s.left for s in pool)
    ship, worth = mean(pool, "shipping"), mean(pool)
    low, high = (sum(s.left * (getattr(s, end) if s.status == "check" else s.price) for s in pool) / left
                 for end in ("low", "high"))
    cost = total_cost(price, ship, tax)
    good = BANDS[1][0]
    unpriced = sum(s.left for s in pool if s.status == "unknown") / left
    ends = tuple(next(name for floor, name in BANDS if x / cost >= floor) for x in (low, high))
    band = ends[0] if ends[0] == ends[1] else "Unsure"
    if unpriced and low / cost < good:
        band = "Unknown"
    needed = max(0, good * cost - worth) / unpriced if unpriced else 0
    sales = min(len(closes), RECENT)
    # A prize with no price may or may not be worth it, so it only counts at the high end.
    pays = [sum(s.left for s in pool if (s.status == "unknown" and end == "high") or
                (getattr(s, end) if s.status == "check" else s.price) >= total_cost(price, s.shipping, tax)) / left
            for end in ("low", "high")]
    missing = [s.title for s in sorted(pool, key=lambda s: -s.left) if s.status == "unknown"]
    return Rating(band, ends, price, bid, sales, bool(sales) and bid > statistics.median(closes[:RECENT]), cost, low, high, *pays,
                  worth / cost, low / cost, high / cost, worth - cost,
                  max(0, (low / good - ship) / (1 + tax)), unpriced, needed, missing)


@dataclass
class Moment:
    change: float | None       # average prize now, minus at the start of the auction
    better_than: float | None  # share of random auctions that would be worse at this point
    chance_better_soon: float  # chance the average prize rises by `step` within `sales`
    sales: int
    step: float


def moment(pool, sold=(), sales=20, step=1.0, runs=2000, seed=0):
    """`sold` is a list of Slots already won, if the Sold tab was read in full."""
    rng = random.Random(seed)
    now = [s.price for s in pool for _ in range(s.left)]
    total, here = sum(now), sum(now) / len(now)
    k = min(sales, len(now) - 1)
    better = 0
    for _ in range(runs):
        t, n = total, len(now)
        for x in rng.sample(now, k):
            t, n = t - x, n - 1
            if t / n >= here + step:
                better += 1
                break
    change = rank = None
    gone = [s.price for s in sold for _ in range(s.left)]
    if gone:
        start = now + gone
        change = here - sum(start) / len(start)
        worse = ties = 0
        for _ in range(runs):
            avg = (sum(start) - sum(rng.sample(start, len(gone)))) / len(now)
            worse += avg < here - 1e-9
            ties += abs(avg - here) <= 1e-9
        rank = (worse + ties / 2) / runs
    return Moment(change, rank, better / runs, k, step)


def span(a, b):
    """"60" or "60-72" in whole numbers."""
    a, b = round(a), round(b)
    return f"{a}" if a == b else f"{a}–{b}"


def headline(r):
    """The lines for the floating window: the rating, the money, the highest good bid, and the bid it assumes."""
    if r.band == "Unknown":
        more = f" and {len(r.missing) - 1} more have" if len(r.missing) > 1 else " has"
        first = f"Unknown: {r.missing[0]}{more} no price"
        advice = f"Good only if {'it is' if len(r.missing) == 1 else 'those are'} worth about ${r.unpriced_worth_needed:,.0f} each"
    else:
        back = f"at least {r.back_low * 100:.0f}" if r.unpriced else span(r.back_low * 100, r.back_high * 100)
        first = f"{r.band}: {back}¢ back per $1 spent"
        if int(r.good_up_to) >= max(1, r.next_bid):  # only name a bid that can still be placed
            advice = f"Bid up to ${int(r.good_up_to)}"
        else:
            advice = f"No {'surely ' * (r.band == 'Unsure')}good bid right now (lowest is ${r.next_bid:.0f})"
        if r.band == "Unsure":
            advice = f"{r.ends[0]} to {r.ends[1]}. {advice}"
    worth = f"at least ${r.worth_low:.0f}" if r.unpriced else f"${span(r.worth_low, r.worth_high)}"
    money = f"Average prize {worth}, total cost ${r.cost:.0f}"
    if not r.sales:
        close = f"No past sales read, so this uses the ${r.price:.0f} next bid. Open Sold"
    elif r.above_usual:
        close = f"Uses the ${r.price:.0f} next bid, above the usual close"
    else:
        rough = ", a rough guess" if r.sales < RECENT else ""
        close = f"Usual close ${r.price:.0f}, from {r.sales} sale{'s' * (r.sales > 1)}{rough}"
    return first, money, advice, close
