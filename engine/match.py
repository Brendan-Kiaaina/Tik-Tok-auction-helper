"""Match a seller's prize title to products in the price catalog.

Returns a price range plus a flag when the title does not settle which product it
is. A wrong match gives a confident wrong answer, so doubt is reported, not hidden.
"""
import datetime
import json
import math
import pathlib
import re
import statistics
import unicodedata
from collections import Counter, defaultdict
from dataclasses import dataclass, field

PHRASES = [
    (r"\be\.?t\.?b\.?s?\b", "elite trainer box"), (r"\bspc\b", "super premium collection"),
    (r"\bupc\b", "ultra premium collection"), (r"\bbwr\b|\bblack white rare\b", "blackwhiterare"),
    (r"\bsir\b|\bspecial illustration rare\b", "specialillustrationrare"),
    (r"\bsar\b", "special art rare"), (r"\bir\b|\billustration rare\b", "illustrationrare"),
    (r"\b(alt|alternate) (full )?art\b|\baa\b", "alternate full art"),
    (r"\bcc\b", "classic collection"), (r"\bfa\b", "full art"),
    (r"\bpc (?=elite trainer)", "pokemon center "),
    (r"\bvan gogh\b", "grey felt hat"), (r"\btag team\b", ""),
    (r"\bgem\W*(pack\W*)?(volume|vol|v)?\W*(?=\d)", "gem pack vol "),
    (r"\bpkc\b", "pokemon center"),
    (r"\bfirst partner box\b", "first partner illustration collection"),
    (r"\bm (?=\w+[ -]ex\b)", "mega "), (r"\bcoin sets?\b", "coinset"), (r"\b30(th)? anniv\w*", "30th celebration"), (r"\bsleeves?\b", "sleeved"),
    (r"\bfur\b", "futuristic rare"), (r"\bgold star\b", "star"),
    (r"\bkr\b", "korean"), (r"\bsymphony\b", "symphonia"),
]
TYPES = {"box", "pack", "bundle", "tin", "blister", "display", "case", "collection", "deck", "coinset"}
ABBREVIATIONS = set("etb etbs spc upc bwr sir ir fur aa cc fa pc psa cgc bgs sgc lot random day night vol volume mar".split())
LOOKALIKE = str.maketrans("0158", "oisb")
# Cyrillic letters that look like Latin ones. The phone sometimes reads "30TH" with them.
CYRILLIC = str.maketrans("завекмнорстухі", "3abekmhopctyxi")
# "HALF CASE OF INFERNO X -400 (KR)PACKS"
CASE_OF_PACKS = r"\b(?:half )?case\b(?: of\b)?(.*?)(\d{2,4})\W*((?:kr|korean)?\W*packs?)\b"
# "HALF CASE OF SEALED HEAT WAVE KR - 450", with the word "packs" cut off. 151 is a set.
CASE_NUMBER = r"\b(?:half )?case\b(?: of\b)?(.*[a-z].*?)-\s*(?!151\b)(\d{3})\W*$"
ODD_SETS = {"Jumbo Cards", "World Championship Decks", "Prize Pack Series Cards",
            "Miscellaneous Cards & Products", "Southeast Asia Exclusives", "Deck Exclusives"}
# Words that change what the product is. If the title lacks one, the plain version is meant.
SPECIAL = {"case", "mini", "display", "code", "jumbo", "sleeved", "half", "costco", "sam", "club",
           "dollar", "general", "center", "exclusive", "international", "retail", "championship",
           "stamped", "stamp", "prize", "set", "fun", "build", "blister", "deck", "world"}
JAPANESE = r"\b(jp|jpn|jap|japan|japanese)\b"
# Words that only sealed products use, for titles whose last word was cut off.
KINDS = {"gx", "vmax", "vstar"}  # a GX box is never a VMAX box
BOXED = {"premium", "deluxe", "special", "sticker", "poster", "pin", "international", "center", "illustration"}
CUT = 33  # phones drop the end of titles about this long, often without a "…"
SAME = {"box", "collection"}  # sellers use these two for each other
MYSTERY = r"\b(random|mystery)\b"
ASIAN = {"cn", "ch", "chinese", "kr", "korean"}
OPENED = r"opened|unsealed|empty"
A_BIT = r"(?:minor|slight|slightly|small|tiny|light)\s+"
PART = r"(?:(?:box|wrap|seal|shrink|plastic|corner|edge)s?\s+)?"
SLIGHT = rf"imp|den|ding|scuff|scratch|creas|worn|wear|tear|bent|corner|edge|flaw|blemish|{A_BIT}"
WORN = r"imperf\w*|damag(?!e (?:pump|mover|counter))\w*|dmg|dent(?:s|ed)?|ding(?:s|ed)?|crush\w*|smash\w*|squish\w*|torn|tears?|ripped|" \
    r"creas\w*|scuff\w*|scratch\w*|worn|flaw\w*|defect\w*|blemish\w*|" + OPENED
SPOT = r"corners?|edges?|wear|bent|holes?|faded"  # also found in names, so only a flaw in brackets or after "slight"
# The words themselves, with any brackets around them. The end may be cut off, as in "(Imperfec…" and "(SLIGHT CORNER D".
CONDITION = [rf"\([^()]*?\b((?:{A_BIT})?{PART}(?:{WORN}))\b[^()]*(?:\)|$)", rf"\(\s*((?:slight|slightly|minor|tiny)\b[^()]*|(?:{A_BIT})?(?:{SPOT})\b[^()]*)(?:\)|$)",
             r"\((imp\w*|dam\w*|dent?|cru\w*|corn\w*|cre|crea|scu\w*|(?:slight|small|minor)\w*(?: \w+)?)\W*$",
             rf"\b((?:{A_BIT})?{PART}(?:{WORN}))\b", rf"\b((?:{A_BIT}|w/ ?|with (?:an? )?)(?:{SPOT}))\b(?: \w{{1,3}}$)?"]
# Price the good version, then take off 10 to 15%. Which of the two is a judgement.
SLIGHT_OFF, DAMAGED_OFF = 10, 15
# Not a guess: a seller's display showed the Super-Premium Collection.
PRISMATIC_SP = r"\b(prismatic (?:evolutions? )?)sp(?= coll)"
# Readings that are likely but not certain: pattern, what replaces it, and what to say about it.
READINGS = [(r"^\W*O\s+(?=[A-Za-z])", "", 'Ignored a stray "O" in front'),
            (r"\b(?:upc|spc|etb|ultra premium collection|super premium collection|elite trainer box)\s+promo?\s*$", "promo",
             "Taken to be the promo card from the box, not the box")]
# Short forms that are probably, but not surely, the first reading: pattern, name, first and second reading.
GUESSES = [(r"\bsp(?= coll)", "Super-Premium", "super premium", "special"),
           (r"\bpkc\b", "Pokemon Center", "pokemon center", " ")]
VERSIONS = {"case", "display", "jumbo", "sleeved", "half", "center", "stamped"}
FILLER = {"the", "a", "of", "and", "with", "random", "lot", "sealed", "raw", "nm", "ch", "chinese",
          "english", "en", "pokemon", "tcg", "mega", "evolution", "promo", "card", "sv", "me", "mar", "holo"}


def fold(s):
    s = unicodedata.normalize("NFKD", s.lower().translate(CYRILLIC))
    return re.sub(r"\b3oth\b", "30th", "".join(c for c in s if not unicodedata.combining(c)))


def tokens(s):
    s = fold(s).replace("’", "'").replace("'s", "")
    for pattern, to in PHRASES:
        s = re.sub(pattern, to, s)
    words = re.findall(r"[a-z]+\d+[a-z]*|\d+(?:th|st|nd|rd)\b|[a-z]+|\d+", s)
    return [w[:-1] if len(w) > 3 and w.endswith("s") and not w.endswith("ss") else w for w in words]


# One-word names are enough: "Iron Hands" has ordinary words in it.
SPECIES = {tokens(n)[0] for n in (pathlib.Path(__file__).parent.parent / "data/pokemon.txt").read_text().split()}


def norm_number(n):
    n = fold(str(n)).split("/")[0]
    return re.sub(r"(?<![1-9])0+(?=\d)", "", n)


@dataclass
class Match:
    title: str
    status: str                 # "matched", "check" or "unknown"
    names: list = field(default_factory=list)
    ids: list = field(default_factory=list)
    price: float | None = None  # best single estimate
    low: float | None = None
    high: float | None = None
    why: str = ""
    source: str = ""            # where the price comes from
    date: str = ""
    sealed: bool = False
    other: dict | None = None   # a second source, {"price", "source", "date"}


class Catalog:
    DISAGREE = 1.15  # flag a price when two sources differ by more than this ratio
    SPREAD = 1.35   # flag a price whose own range is wider than this ratio
    LISTING = 1.25  # flag a market price when the cheapest copy for sale costs this much more
    WEAK = 0.8      # flag a match when the title fits the product less well than this
    OLD = 14        # flag a price older than this many days
    MARGIN = 0.25   # assumed error for estimates, shop, graded and old prices; a guess, not measured

    def __init__(self, items, extra=(), checks=(), updated="", today=None):
        # Japanese cards under $1 are left out to keep the app small.
        self.items, self.today = [], today or datetime.date.today()
        second = {c["name"]: c for c in checks}
        for i in items:
            market = [v["market"] for v in i["prices"].values() if v["market"]]
            if (i.get("japanese") and max(market, default=1) < 1) or i["rarity"] == "Code Card" \
                    or "code card" in i["name"].lower() or not (market or i["sealed"]):
                continue
            source = {"source": "TCGplayer market price"}
            if not market:
                # Kept so that its title is not given to another product. A lone asking price is often
                # too high: for products that do sell, 9 in 10 sell for over 55% of it.
                ask = min((v["low"] for v in i["prices"].values() if v["low"]), default=0)
                market = [round(0.55 * ask, 2), ask]
                source = {"source": "TCGplayer lowest asking price", "asking": bool(ask)}
            self.items.append({**i, "low": min(market), "high": max(market), **source,
                               "date": updated[:10], "other": second.get(i["name"]),
                               "listing": min((v["low"] for v in i["prices"].values() if v["market"] and v["low"]), default=None)})
        for i in extra:
            self.items.append({"prices": {}, "rarity": None, "number": None, "grade": None, "japanese": False, "korean": False, **i})
        self.index, df = defaultdict(set), Counter()
        for k, i in enumerate(self.items):
            i["name_tok"] = set(tokens(re.sub(r"\S*\d+/\d+\S*", " ", i["name"])))
            i["type"] = self._type(tokens(re.sub(r"[\[(].*?[\])]", " ", i["name"])))
            i["all_tok"] = i["name_tok"] | set(tokens(i["set"])) | set(tokens(i["rarity"] or ""))
            i["num"] = norm_number(i["number"]) if i["number"] else None
            for t in i["all_tok"]:
                self.index[t].add(k)
                df[t] += 1
        n = len(self.items)
        self.idf = {t: math.log(n / c) for t, c in df.items()}
        self.vocab = Counter(w for i in self.items for w in
                             set(re.findall(r"[a-z]+", fold(f"{i['name']} {i['set']} {i['rarity'] or ''}"))))
        self.vocab.update({w: 1000 for w in ABBREVIATIONS | FILLER})

    @classmethod
    def load(cls, path, extra_path=None, today=None):
        extra = json.load(open(extra_path)) if extra_path else {}
        catalog = json.load(open(path))
        return cls(catalog["items"], extra.get("items", ()), extra.get("checks", ()), catalog["updated"], today)

    def weight(self, t):
        return self.idf.get(t, 6.0) * (0.25 if t in FILLER else 1)

    def _repair(self, m):
        """Fix one misread letter in a word the catalog has never seen."""
        w = m[0]
        if w in self.vocab or not re.search("[a-z]", w) or re.fullmatch(r"\d+(x|st|nd|rd|th)|[a-z]{1,4}\d+", w):
            return w
        plain = w.translate(LOOKALIKE)
        if plain in self.vocab:
            return plain
        if len(w) < 3:
            return w
        abc = "abcdefghijklmnopqrstuvwxyz"
        near = {w[:i] + c + w[i + 1:] for i in range(len(w)) for c in abc}
        if len(w) >= 5:  # "lucairo"
            near |= {w[:i] + w[i + 1] + w[i] + w[i + 2:] for i in range(len(w) - 1)}
        if len(w) >= 6:
            near |= {w[:i] + w[i + 1:] for i in range(len(w))}
        if len(w) >= 5:  # "heros"
            near |= {w[:i] + c + w[i:] for i in range(len(w) + 1) for c in abc}
        near = [x for x in near if x in self.vocab and (len(w) > 3 or "l" in w)]
        return min(near, key=lambda x: (-self.vocab[x], x)) if near else w

    @staticmethod
    def _type(tok):
        """What the product is: the last product word, so "gem pack 6 booster box" is a box."""
        return next((t for t in reversed(tok) if t in TYPES), None)

    @staticmethod
    def _finish(tok):
        """Complete a product word that was cut off, such as "collectio" or "elite trainer"."""
        if tok[-2:] == ["elite", "trainer"] or tok[-1:] == ["elite"]:
            return tok[:tok.index("elite")] + ["elite", "trainer", "box"]
        last = tok[-1] if tok else ""
        if len(last) >= 2 and "elite".startswith(last):
            return tok[:-1] + ["elite", "trainer", "box"]
        if tok[-2:-1] and tok[-2] in BOXED and last and "collection".startswith(last):
            return tok[:-1] + ["collection"]
        if tok[-2:] == ["single", "pack"]:
            return tok + ["blister"]
        if tok[-2:-1] == ["pack"] and last and "blister".startswith(last):
            return tok[:-1] + ["blister"]
        for word, size in (("collection", 4), ("bundle", 3), ("blister", 2)):
            if len(last) >= size and word.startswith(last):
                return tok[:-1] + [word]
        return tok

    def _join(self, text):
        """Put back together a word that was read as two, such as "p in"."""
        def known(w):
            return len(w) > 1 and w in self.vocab
        out = []
        for part in re.split(r"( )", text):
            if len(out) > 1 and out[-1] == " " and out[-2].isalpha() and part.isalpha() \
                    and known(out[-2] + part) and not (known(out[-2]) and known(part)):
                out.pop()
                out[-1] += part
            else:
                out.append(part)
        return "".join(out)

    def _candidates(self, tok, sealed, grade, number, japanese, korean):
        ids = set()
        for t in sorted((t for t in tok if t in self.index), key=lambda t: len(self.index[t]))[:4]:
            ids |= self.index[t]
        for k in ids:
            i = self.items[k]
            if i.get("japanese", False) == japanese and i.get("korean", False) == korean and i["sealed"] == sealed and i.get("grade") == grade \
                    and (number is None or i["num"] == number):
                yield i

    def _score(self, tok, item, truncated):
        q = set(tok)
        want = sum(self.weight(t) for t in q)
        # The last word of a cut-off title may be a fragment, such as "colle".
        last = tok[-1] if truncated and tok else None
        hit = sum(self.weight(t) for t in q if t in item["all_tok"] or
                  (t == last and any(x.startswith(t) for x in item["all_tok"])))
        extra = item["name_tok"] - q
        if last:
            extra = {t for t in extra if not t.startswith(last)}
        penalty = 0.12 * bool(extra & SPECIAL or (item["set"] in ODD_SETS and not item["sealed"]))
        penalty += sum(0.015 for t in extra if t not in FILLER and t not in SPECIAL)
        penalty += 0.1 * bool(item["sealed"] and (q & KINDS) - item["all_tok"])
        if q & SPECIES:
            penalty += 0.05 * len(extra & SPECIES)  # a box for two Pokemon is not the box for one
        return hit / want - penalty if want else 0

    def match(self, title):
        """English products first. A Japanese one is used if the title says so or nothing else fits."""
        for pattern in CONDITION:
            said = re.search(pattern, title, re.I)
            if said:
                r = self._any_language((title[:said.start()] + " " + title[said.end():]).strip())
                return self._worn(r, title, said[1].lower())
        r = self._any_language(title)
        note = re.search(r"\(([A-Za-z ,.'&-]+)(?:\)|$)", title)
        if r.status != "unknown" or not note or set(tokens(note[1])) & (TYPES | ASIAN | VERSIONS | {"japanese", "jp", "lot"}):
            return r
        # The note is in words this does not know, so price the product without it, and say so.
        r = self._any_language((title[:note.start()] + " " + title[note.end():]).strip())
        r.title = title
        if r.status != "unknown":
            r.low = round(r.low * (100 - DAMAGED_OFF) / 100, 2)
            r.why = ". ".join(filter(None, [f'Priced without the words "{note[1].strip().lower()}"', r.why if r.status == "check" else ""]))
            r.status = "check"
        return r

    @staticmethod
    def _worn(r, title, word):
        """Market prices are for good condition. A flawed sealed product is taken as worth 10 or 15% less.
        An opened one, and any flaw on a single card, can cost far more, so those get a range that reaches lower."""
        r.title = title
        if r.status == "unknown":
            return r
        opened, word = re.search(OPENED, word), word.strip()
        if r.sealed and not opened:
            off = SLIGHT_OFF if re.match(SLIGHT, word) else DAMAGED_OFF
            why = f'{off}% taken off because the title says "{word}". The {off}% is an assumption'
            r.low, r.high, r.price = (round(x * (100 - off) / 100, 2) for x in (r.low, r.high, r.price))
        else:
            part, name = (0.1, "a tenth") if opened else (0.5, "half")
            why = f'Title says "{word}", assumed to be worth {name} to all of the usual price'
            r.low, r.price = round(r.low * part, 2), round(r.price * (1 + part) / 2, 2)
            r.why, r.status = r.why if r.status == "check" else "", "check"
        r.why = f"{why}. {r.why}" if r.why and r.status == "check" else why
        return r

    def _any_language(self, title):
        title = re.sub(PRISMATIC_SP, r"\1super premium", title, flags=re.I)
        for pattern, to, note in READINGS:
            plain = re.sub(pattern, to, title, flags=re.I)
            if plain != title:
                r = self._any_language(plain)
                if r.status != "unknown":
                    r.why = ". ".join(filter(None, [r.why if r.status == "check" else "", note]))
                    r.status = "check"
                r.title = title
                return r
        for pattern, name, first, second in GUESSES:
            said = re.search(pattern, title, re.I)
            if not said:
                continue
            r, other = (self._any_language(title[:said.start()] + w + title[said.end():]) for w in (first, second))
            if r.status == "unknown":
                return r
            why = [r.why] if r.status == "check" else []
            r.title, r.status, r.why = title, "check", ". ".join(why + [f'"{said[0].upper()}" taken to mean {name}'])
            if other.status != "unknown":
                r.low, r.high = min(r.low, other.low), max(r.high, other.high)
            return r
        if re.search(JAPANESE, fold(title)):
            return self._find(title, True)
        r = self._find(title, False)
        if r.status == "unknown":
            other = self._find(title, True, self.WEAK)
            if other.status != "unknown":
                note = "Only a Japanese version was found"
                other.why = f"{note}. {other.why}" if other.status == "check" else note
                other.status = "check"
                return other
        return r

    def _find(self, title, japanese, least=0.62):
        r = self._look(title, japanese, least, False)
        if r is None:  # cut off before it said what it is, so try the boxes first
            r = self._look(title, japanese, least, True)
            if r.status == "unknown":
                r = self._look(title, japanese, least, False, True)
            if r.status == "matched":
                r.status, r.why = "check", "Title is cut off, so it may be a different product"
                r.low, r.high = round(r.low * (1 - self.MARGIN), 2), round(r.high * (1 + self.MARGIN), 2)
        return r

    def _look(self, title, japanese, least, boxed, card=False):
        """`boxed` and `card` say what to look for. With neither, None means the title does not say."""
        text = re.sub(JAPANESE, " ", fold(title.rstrip("… "))).strip()
        end = re.search(r"[a-z]+$", text)
        truncated = title.rstrip().endswith("…") or \
            bool(len(title.strip()) >= CUT and end and tokens(end[0])[0] not in TYPES)
        last = end[0] if truncated and end else ""  # may be a fragment, so it is not a misspelling
        text = re.sub(r"[a-z0-9]+", self._repair, self._join(re.sub(r"\s+", " ", text[:len(text) - len(last)]))) + last
        m = re.match(r"\(?\s*(\d+)\s*x\b\s*([^)]*lot\))?", text)
        times = int(m[1]) if m else 1
        if m:
            text = text[m.end():]
            if m[2]:  # "(2X UPC LOT) ... BUNDLE" names the lot twice
                text = re.sub(r"\bbu(n(d(l(e)?)?)?)?$", "", text.strip())
        packs = re.search(CASE_OF_PACKS, text)
        cut_case = None if packs or TYPES & set(tokens(text)) - {"case"} else re.search(CASE_NUMBER, text)
        packs = packs or cut_case
        if packs:  # sold by the case, so price it by the number of packs
            times *= int(packs[2])
            text = text.replace(packs[0], f"{packs[1]} {'pack' if cut_case else packs[3]}")
        g = re.search(r"\b(psa|cgc|bgs|sgc)\s*(10|[1-9](?:\.5)?)\b", text)
        grade = f"{g[1]} {g[2]}".upper() if g else None
        if g:
            text = text.replace(g[0], " ")
        text = re.sub(r"\b(gem\b[ a-z]*)#", r"\1 ", text)  # "GEM #4" is a volume, not a card number
        n = re.search(r"#\s*([a-z]*\d+)", text) or re.search(r"(?<!\d)((?:gg|tg)?\d{1,3})/(?:gg|tg)?\d{2,3}\b", text) \
            or re.search(r"\b((?:gg|tg|h|sm|swsh|svp|rc)\d+)\b", text)
        number = norm_number(n[1]) if n else None
        if n:
            text = text.replace(n[0], " ")
        tok = tokens(re.sub(r"\(?random\w*\)?", " ", text))
        if re.search(MYSTERY, text) and "pack" in tok and not set(tok) - ASIAN - FILLER - {"pack", "booster", "mystery"}:
            low, high = (1, 10) if japanese or ASIAN & set(tok) else (3, 30)
            return Match(title, "check", ["Mystery pack"], [], low * times, low * times, high * times,
                         f"Mystery pack, assumed to be worth ${low} to ${high}", "Assumption")
        korean = "korean" in tok  # never priced as the Japanese or English version
        if truncated:
            tok = self._finish(tok)
        types = TYPES & set(tok) - ({"collection"} if "classic" in tok else set())
        lot = m[2] if m else None
        sealed = not number and not grade and "promo" not in tok and \
            bool(types or lot or boxed or (truncated and BOXED & set(tok)))
        if truncated and not (sealed or number or grade or card or "promo" in tok):
            return None

        either = re.search(r"(\w+)/(\w+)", text)
        if either and not number:
            if not sealed:
                return self._pair(title, text, japanese)
            # "DAY/NIGHT BUNDLE" means one of each, so price both and combine.
            whole = re.sub(r"[a-z0-9]+", self._repair, fold(title))
            a, b = (self._find(whole.replace(either[0], w), japanese) for w in either.groups())
            if a.price and b.price:
                doubts = [p.why for p in (a, b) if p.status == "check"]
                return Match(title, "check" if doubts else "matched", a.names + b.names, a.ids + b.ids,
                             round((a.price + b.price) / 2, 2), round((a.low + b.low) / 2, 2),
                             round((a.high + b.high) / 2, 2), doubts[0] if doubts else "One of each version", a.source, a.date)
        if not tok:
            return Match(title, "unknown", why="No readable name")
        if lot:
            tok = [t for t in tok if t not in TYPES] + [t for t in tokens(lot) if t != "lot"]
        found = self._candidates(tok, sealed, grade, number, japanese, korean)
        if sealed:
            volumes = {t for t in tok if t.isdigit()}  # Gem Pack 4 is not Gem Pack 6
            kind = self._type(tok)
            count = re.search(r"\d[ -]?pack", text)  # "3-pack blister"
            found = (i for i in found if (kind in (None, i["type"]) or {kind, i["type"]} == SAME) and volumes <= i["all_tok"] and
                     ("set" in tok or count or not re.search(r"set of|set \[|\d-pack", i["name"], re.I)))
        if "promo" in tok:
            found = (i for i in found if i["rarity"] == "Promo")
        species = SPECIES & set(tok[:-1] if truncated else tok)
        scored = sorted(((self._score(tok, i, truncated) - 0.05 * (sealed and kind not in (None, i["type"])), i)
                         for i in found if species <= i["all_tok"]), key=lambda x: (-x[0], x[1]["name"], x[1]["set"]))
        if sealed and species:  # another box for that Pokemon is a usable guess, and is marked as one
            least = min(least, 0.5)
        if not scored or scored[0][0] < least:
            why = f"No {grade} price in the catalog" if grade and not scored else "No Korean price for this" if korean else "No close match"
            return Match(title, "unknown", why=why,
                         names=[i["name"] for _, i in scored[:3]])
        if not scored[0][1]["high"] and scored[0][0] < 0.9:  # not surely the product nobody has a price for
            priced = [(s, i) for s, i in scored if i["high"] and s >= least]
            scored = priced or scored
        best = scored[0][0]
        top = [i for s, i in scored if s >= best - 0.02]
        if not any(i["high"] for i in top):  # the right product, but nobody knows its price
            exact = top[0]
            scored = [(s, i) for s, i in scored if i["set"] == exact["set"] and i["high"]
                      and i["name_tok"] ^ exact["name_tok"] <= VERSIONS]
            if not scored:
                return Match(title, "unknown", why=f"TCGplayer has no price for {exact['name']}", names=[exact["name"]])
            top = [scored[0][1]]
        partly = any(not i["high"] for i in top)
        scored = [(s, i) for s, i in scored if i["high"]]
        top = [i for i in top if i["high"]]
        others = [i for s, i in scored if i not in top and s >= best - 0.15][:3]  # a lower one is another product
        near = []
        if truncated and sealed and not lot:  # the hidden words may name the dearer version
            near = [i for s, i in scored if s >= best - 0.15 and "center" in i["name_tok"]]
        elif not sealed and not number:
            near = [i for s, i in scored if s >= best - 0.15 and i not in top]
        elif number and top[0]["high"] < 5:  # sellers rarely list a cheap card, so suspect a stamped version
            near = [i for s, i in scored if s >= best - 0.2 and i not in top]
        r = self._result(title, top, near, times, truncated, best, tok, others)
        if packs:
            why = f"Counted as {packs[2]} packs"
            if top[0].get("bulk"):  # that many packs cost what the boxes cost, not the single-pack price
                r.low, r.high = (round(x * times, 2) for x in top[0]["bulk"])
                r.price, r.status, r.why = round((r.low + r.high) / 2, 2), "matched", ""
                why += ", at the price per pack of a box"
            r.why = ". ".join(filter(None, [why, r.why if r.status == "check" else ""]))
        if partly:
            r.status, r.why = "check", ". ".join(filter(None, [r.why if r.status == "check" else "", "Some versions have no price"]))
        return r

    def _result(self, title, top, near, times, truncated, score, tok, others):
        mids = [(i["low"] + i["high"]) / 2 for i in top]
        price = statistics.median(mids) * times
        # With many possible versions, ignore the most extreme tenth at each end.
        cut = len(top) // 10 or (1 if len(top) > 5 else 0)
        low = sorted(i["low"] for i in top)[cut] * times
        high = sorted(i["high"] for i in top)[-1 - cut] * times
        r = Match(title, "matched", [f"{i['name']} ({i['set']})" for i in top],
                  [i["id"] for i in top], round(price, 2), round(low, 2), round(high, 2))
        if len(top) > 1 and high > 1.35 * low:
            r.status, r.why = "check", f"{len(top)} versions fit this title"
        elif times > 1 and not top[0]["sealed"]:
            r.status, r.why = "check", "Several copies of a single card is unusual"
            r.low = round(low / times, 2)
        elif len(top) > 1:
            r.why = f"{len(top)} similar versions"
        far = [i for i in near if not low / 1.35 <= i["high"] * times <= high * 1.35]
        if r.status == "matched" and far:
            alt = max(far, key=lambda i: i["high"])
            r.status = "check"
            r.why = f"{'Title is cut off' if truncated else 'No card number'}; could be {alt['name']} (${alt['high'] * times:,.0f})"
            r.low = min(r.low, round(min(i["low"] for i in far) * times, 2))
            r.high = max(r.high, round(alt["high"] * times, 2))
        r.sealed = top[0]["sealed"]
        r.source, r.date = top[0].get("source", ""), top[0].get("date", "")
        other = top[0].get("other") if len(top) == 1 else None
        if other:
            r.other = {**other, "price": round(other["price"] * times, 2)}
        self._doubt(r, top, times, score, tok, others)
        return r

    def _doubt(self, r, top, times, score, tok, others):
        """Add every reason to doubt the price, and widen its range to match."""
        why = [r.why] if r.status == "check" else []
        first, spread = top[0], r.high > self.SPREAD * r.low
        missing = sorted((set(tok) & VERSIONS) - first["all_tok"])
        if score < self.WEAK and not missing:
            why.append("Title is not a close match")
            # It may be another product, so the range covers the next closest ones.
            r.low = round(min([r.price * 0.5] + [i["low"] * times for i in others]), 2)
            r.high = round(max([r.price * 1.5] + [i["high"] * times for i in others]), 2)
        if first.get("asking"):
            why.append("Only asking prices, no recent sales" if "lowest" in first["source"]
                       else "Shop asking prices, few or no sales found")
        if first.get("estimate"):
            why.append("Worked out from box prices")
        rare = first.get("grade") and not first.get("often")  # some graded cards sell every day
        if rare:
            why.append("Graded cards often have few sales")
        if missing:
            why.append(f"No price for the {missing[0]} version")
        old = bool(r.date) and (self.today - datetime.date.fromisoformat(r.date)).days > self.OLD
        if old:
            why.append(f"Price is from {r.date}")
        if old or missing or rare or first.get("asking") or first.get("estimate"):
            r.low = min(r.low, round(r.price * (1 - self.MARGIN), 2))
            r.high = max(r.high, round(r.price * (1 + self.MARGIN), 2))
        if r.other and max(r.price, r.other["price"]) > self.DISAGREE * min(r.price, r.other["price"]):
            why.append(f"{r.other['source']} say ${r.other['price']:,.0f}")
            r.low, r.high = min(r.low, r.other["price"]), max(r.high, r.other["price"])
        listing = (first.get("listing") or 0) * times
        if len(top) == 1 and listing > self.LISTING * r.high:
            why.append(f"Cheapest for sale is ${listing:,.0f}")
            r.high = round(listing, 2)
        if not why and spread:
            why.append(f"Prices run from ${r.low:,.2f} to ${r.high:,.2f}")
        if why:
            r.status, r.why = "check", ". ".join(why)

    def _pair(self, title, text, japanese):
        a, b = text.split("/", 1)
        b = re.sub(r"\bset\b", "", b)
        shared = " ".join(re.findall(r"\w+", b)[1:])
        parts = [self._find(f"{a} {shared}", japanese), self._find(b, japanese)]
        if any(p.price is None for p in parts):
            return Match(title, "unknown", why="Two prizes in one title")
        return Match(title, "check", sum((p.names for p in parts), []), sum((p.ids for p in parts), []),
                     round(sum(p.price for p in parts), 2), round(sum(p.low for p in parts), 2),
                     round(sum(p.high for p in parts), 2), "Two prizes in one title", parts[0].source, parts[0].date)
