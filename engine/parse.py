"""Turn lines of text read from the TikTok prize list into prize rows.

The list scrolls, so each frame shows only a few rows. `stitch` joins frames by
lining rows up in order, and `complete` checks the result against TikTok's own total.
"""
import re
from collections import Counter
from dataclasses import dataclass
from functools import lru_cache

DETAIL = re.compile(
    r"([\dOlI,]+)\s*[a-z]{3,5}\W+Prob\w*\W+([\d.,]+(?:\s\d\d)?)\s*%\W*(?:\$?\s*([\d.,]+)|free)\s*ship", re.I)
AVAILABLE = re.compile(r"Available\s+([\d,]+)", re.I)
SOLD = re.compile(r"\bSold\s+([\d,]+)", re.I)
BID = re.compile(r"\bBid\s*\$\s*([\d,]+(?:\.\d\d)?)", re.I)
LEFT = re.compile(r"([\d,]+)\s*/\s*([\d,]+)\s*left", re.I)
# Text around the list, and every line of this app's own window, which is on the screen too.
NOT_TITLE = re.compile(
    r"^(available|sold \d|bid for a chance|the available|no more items|learn more|next bid"
    r"|(great|good|so-so|poor|unsure|unknown|unclear):|(great|good|so-so|poor) (to|even)\b|[<\d–-]+% chance"
    r"|\$\d+ (usual|next)|bid up to|no (surely )?good bid|no past sales|not sure of|good only|open (the|it)|then scroll"
    r"|read \d+ of|keep scrolling|new auction|not reading|open auction|scroll the|whole list read|now tap|tap sold|reopen|\d+ sales? missed|last \d+ spins|usual close|uses the|can.?t read"
    r"|move this window|costs \$|worth \$)", re.I)


@dataclass(frozen=True)
class Prize:
    title: str
    left: int
    probability: float
    shipping: float

    @property
    def key(self):
        return re.sub(r"[^a-z0-9]", "", self.title.lower()), self.left


def _int(s):
    return int(s.replace(",", "").translate(str.maketrans("OlI", "011")))


def clean_title(s):
    s = re.sub(r"[^\w\s#&/().,'…+-]", " ", s)
    cut = re.search(r"(…|\.\.\.?)\s*$", s)
    return re.sub(r"\s+", " ", s[:cut.start()] if cut else s).strip(" .") + ("…" if cut else "")


HALF = re.compile(r"\bprob\w*\W+[\d.,]+\s*%\W*$", re.I)
SHIPPING_ONLY = re.compile(r"^\W*(?:[\d.,]+|free)\s*ship", re.I)


def joined(lines):
    """Put a row's details back on one line when the shipping was read apart from the rest, just before or after it.

    Without any shipping text the row stays rejected: it is never assumed to be free.
    """
    out, spare, i = [], None, 0
    while i < len(lines):
        line = lines[i]
        i += 1
        if SHIPPING_ONLY.search(line):
            spare = line  # never a title
            continue
        if HALF.search(line):
            if i < len(lines) and SHIPPING_ONLY.search(lines[i]):
                line += ", " + lines[i]
                i += 1
            elif spare:
                line += ", " + spare
        out.append(line)
        spare = None
    return out


def parse_frame(lines):
    """Rows with both a title and a details line. Rows cut off by the edge are dropped."""
    rows, title = [], None
    for line in joined(lines):
        m = DETAIL.search(line)
        if m:
            if title:
                rows.append(Prize(title, _int(m[1]), float(re.sub(r"[,\s]", ".", m[2])),
                                  float((m[3] or "0").replace(",", "."))))  # or free
            title = None
        elif re.search(r"[A-Za-z]{2}", line) and not NOT_TITLE.search(line.strip()):
            title = clean_title(line)
    return rows


def total_available(lines):
    for line in lines:
        m = AVAILABLE.search(line)
        if m:
            return _int(m[1])
    return None


@lru_cache(maxsize=None)
def similarity(a, b):
    """1 for equal strings, 0 for nothing in common (edit distance)."""
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        last, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            last, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, last + (x != y))
    return 1 - row[-1] / max(len(a), len(b), 1)


class Slot:
    """One place in the prize list, with every title read for it."""

    def __init__(self, row, top):
        self.prize = row
        self.titles, self.frames, self.edge = {}, 0, True
        self.see(row, top)

    def see(self, row, top):
        """Misreads differ from each other, so the title read most often wins.

        The top row can be cut off, so its title counts for less.
        """
        self.frames += 1
        self.edge = self.edge and top  # never seen below the top row
        votes = self.titles.get(row.key, (0, row))[0] + (1 if top else 3)
        self.titles[row.key] = votes, row
        self.prize = max(self.titles.values(), key=lambda t: t[0])[1]


class PrizeList:
    """The whole prize list, built from the few rows each frame shows.

    Rows are lined up with the list in order. A row must agree on count and
    shipping, and roughly on its title, to be the same prize.
    """
    SAME = 0.6  # misread titles score above this, unless cut off at the top edge

    def __init__(self, available=None):
        self.available = available
        self.slots, self.last, self.waiting = [], [], []
        self.together = Counter()  # most copies of a row seen in one frame

    @property
    def prizes(self):
        """Every prize read, never more than TikTok's own total.

        If there are too many, keep the most-seen prizes that add up to the most.
        """
        slots, kept = [], Counter()
        for s in self.slots:  # the same title twice is one prize, unless both were on screen at once
            kept[s.prize.key] += 1
            if kept[s.prize.key] <= max(1, self.together[s.prize.key]):
                slots.append(s)
        if self.available is None or sum(s.prize.left for s in slots) <= self.available:
            return [s.prize for s in slots]
        best = {0: (0, ())}  # total left -> (times seen, slots kept)
        for i, s in enumerate(slots):
            for total, (seen, chosen) in list(best.items()):
                new, score = total + s.prize.left, seen + s.frames
                if new <= self.available and score > best.get(new, (-1,))[0]:
                    best[new] = score, chosen + (i,)
        return [slots[i].prize for i in best[max(best)][1]]

    def read(self, rows):
        if self.available:  # a misread number does not fit its own percentage
            rows = [r for r in rows if abs(100 * r.left / self.available - r.probability) < 0.06]
        if not rows:
            return
        if rows == self.last:  # not scrolling: the titles have had their vote
            for s in self.slots:
                s.frames += any(s.prize.key == r.key for r in rows)
            if not self.waiting:
                return
        self.last = rows
        self.together |= Counter(r.key for r in rows)
        pairs = self._line_up(rows)
        if not self.slots:
            self.slots = [Slot(r, i == 0) for i, r in enumerate(rows)]
        elif any(self.slots[j].prize.key == rows[i].key for i, j in pairs.items()):
            self.waiting = []
            self._merge(rows, pairs)
        else:
            self._jump(rows)

    def _line_up(self, rows):
        """Best in-order matching of rows to slots, as {row index: slot index}."""
        n, m = len(rows), len(self.slots)
        known = {s.prize.key for s in self.slots}
        score = [[self._same(r, s, r.key not in known and (i == 0 or s.edge)) for s in self.slots]
                 for i, r in enumerate(rows)]
        best = [[0.0] * (m + 1) for _ in range(n + 1)]
        for i in range(n - 1, -1, -1):
            for j in range(m - 1, -1, -1):
                best[i][j] = max(best[i + 1][j], best[i][j + 1],
                                 best[i + 1][j + 1] + score[i][j] if score[i][j] else 0)
        pairs, i, j = {}, 0, 0
        while i < n and j < m:
            if score[i][j] and best[i][j] == best[i + 1][j + 1] + score[i][j]:
                pairs[i] = j
                i, j = i + 1, j + 1
            elif best[i][j] == best[i][j + 1]:
                j += 1
            else:
                i += 1
        return pairs

    def _same(self, row, slot, cut):
        a, b = row, slot.prize
        if (a.left, a.shipping) != (b.left, b.shipping):
            return 0
        s = similarity(a.key[0], b.key[0])
        if s >= self.SAME:
            return s ** 3  # cubed, so exact titles win
        return 0.01 if cut else 0  # one of the titles may be cut off

    def _merge(self, rows, pairs):
        place = len(self.slots)
        for i in range(len(rows) - 1, -1, -1):  # from the bottom, so positions stay valid
            if i in pairs:
                place = pairs[i]
                slot = self.slots[place]
                if i > 0 or similarity(rows[i].key[0], slot.prize.key[0]) >= self.SAME:
                    slot.see(rows[i], i == 0)
            else:
                if not any(k > i for k in pairs):
                    place = max(pairs.values()) + 1
                self.slots.insert(place, Slot(rows[i], i == 0))

    def _jump(self, rows):
        """Nothing here is known yet. Add it once two frames agree on a title."""
        seen = {r.key for r in self.waiting}
        self.waiting = rows[1:]  # the top title may be cut off
        if any(r.key in seen for r in self.waiting):
            self.slots += [Slot(r, False) for r in self.waiting]
            self.waiting = []


PRICE = re.compile(r"\$\s*([\d,]+\.\d\d)\s*$")
BUYER = re.compile(r"\*{2,}|^\W*\w{1,3}\W*$")  # "ab******"


def parse_sold(lines):
    """(title, winning bid) rows from the Sold tab, newest first. Buyer names are dropped."""
    rows, title, price = [], None, None
    for line in lines:
        m = PRICE.search(line)
        if m:
            price, line = float(m[1].replace(",", "")), line[:m.start()]
        if re.search(r"[A-Za-z]{2}", line) and not BUYER.search(line) and not NOT_TITLE.search(line.strip()):
            title = clean_title(line)
        if title and price is not None:
            rows.append((title, price))
            title = price = None
    return rows


def join_sold(old, new):
    """Extend the sold list with a frame that overlaps its end by two rows or more."""
    for n in range(min(len(old), len(new)), 1, -1):
        for at in range(len(old) - n, -1, -1):
            if old[at:at + n] == new[:n]:
                return old + new[n:] if at + n == len(old) else old
    return old or new


def stitch(frames, available=None):
    prizes = PrizeList(available)
    for rows in frames:
        prizes.read(rows)
    return prizes.prizes


def complete(rows, available):
    return available is not None and sum(r.left for r in rows) == available
