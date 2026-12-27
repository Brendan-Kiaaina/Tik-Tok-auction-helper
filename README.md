# Auction Helper

An iPhone app that reads live TikTok Pokémon auctions on screen, prices every prize, and estimates the value back per $1 bid.

**Built with:** Swift, SwiftUI, ScreenCaptureKit, Vision, Python, pytest, GitHub Actions

## The problem

In these auctions you don't bid on an item, but on a random draw from a pool of hundreds of prizes: a few
expensive boxes, and a lot of $2 packs. The seller shows every prize and its odds, but nobody can price 300 items
in their head before the timer runs out. This app does it for you and shows the answer in a small window that floats
over TikTok:

```
Poor: 61–65¢ back per $1 spent
12% chance of a prize worth $42 or more
$35 usual close = $42 with tax and shipping
No good bid right now (lowest is $35)
```

It only advises. It never bids or taps, and it runs on the phone: screen images are not saved or sent anywhere.

## How it works

```
screen frames ──> text ──> prize list ──> product + price ──> rating
 ScreenCaptureKit  Vision   PrizeList      Catalog             Auction
```

1. **Read the screen.** ScreenCaptureKit supplies frames and Apple's Vision framework turns them into text, up to
   5 times a second. The result is shown in a Picture in Picture window, which iOS lets float over other apps.
2. **Rebuild the list.** Only a few prizes fit on screen, so frames taken while scrolling are lined up and joined.
   TikTok shows how many prizes are left, and the app says when its own count doesn't match.
   Prizes sold while it wasn't watching are taken off the list using TikTok's Sold tab.
3. **Identify each prize.** Sellers write `(2X UPC LOT) 30TH DAY/NIGHT BUNDLE…`, the phone cuts titles off, and
   text reading makes mistakes. Titles are normalised, misread letters repaired, and candidates scored by how rare
   the words they share are (inverse document frequency). Quantity, grade, language and damage are read too.
4. **Rate the bet.** The rating is the average prize value for each $1 of bid, tax and shipping.
5. **Notice a new auction.** When you swipe to another seller, the old rating is wrong. The app watches for prizes that
   aren't on its list and counts that sales can't explain, then starts over. One misread frame is not enough to trigger
   it, and going back to an earlier auction brings its list back.

| Rating | Back per $1 |
|---|---|
| Great | $1.00 or more |
| Good | 90¢ or more |
| So-so | 75¢ or more |
| Poor | less than that |

## Design decisions

**Say when a price isn't certain.** A confident wrong answer costs real money. A vague title, two sources more than
15% apart, or a price over 14 days old gives a range instead of a number. If the range crosses a rating, the app
says "Unsure". A prize with no price counts as $0, and unless the rest is already good, the rating is "Unknown".

**Rate the likely closing price, not the current bid.** A $1 opening bid always looks great. The app reads past
winning bids and uses the median of the last 8.

**Value per dollar, not dollars.** Auctions start anywhere from $1 to $60, so a fixed profit or loss can't compare them.

**Waiting doesn't help on average.** It is tempting to wait for the cheap prizes to go. Each draw is random, so the
expected value of the next draw stays the same: many small gains are balanced by rare big drops. A simulation in
[`tests/test_engine.py`](tests/test_engine.py) checks this. What does help is being choosy about which auction to enter.

**A streak is not a signal.** The app compares the odds before and after the last 20 prizes won, because the prizes
that are gone do change what is left. The rating already counts that, so a run of bad prizes never raises it twice.

## Accuracy

- **On the phone:** a live test read all 368 of 368 prizes and found a price for each one.
- **Stress test, older boxes and tins:** 1,151 products with a known price, given shortened, misspelled and cut-off
  titles. 91% got the right price, though over a third of those were flagged as unsure. 1% were wrong with no warning.
- **Stress test, single cards:** 200 random cards worth $15 or more. 40% were matched firmly, 58% were flagged as
  unsure, and 2% were wrong with no warning. Single cards are the weakest part.

The stress-test titles are made up by rules, so those scores are a guide, not real-world accuracy. The rating bands,
the 25% margin on uncertain prices and the 10% taken off slightly damaged boxes are judgement calls, not measurements.

## Concepts applied

| Idea | Where |
|---|---|
| Expected value, drawing without replacement | `rate` in `engine/value.py` |
| Value of information: only ask about a prize if the answer could change the result | `advise` in `engine/value.py` |
| Monte Carlo simulation | `moment` in `engine/value.py` |
| Text similarity and spelling repair | `engine/match.py` |
| Testing against made-up noisy input | `tests/synthetic.py`, `tests/old_boxes.py` |

The rules were worked out in Python first, where they are quick to test, then written again in Swift for the phone.

## Getting started

**No price data is included**, because TCGplayer and PriceCharting don't allow it to be republished. The first
command downloads TCGplayer prices from [TCGCSV](https://tcgcsv.com). You need Python 3.11 or later.

```sh
python -m engine.fetch_prices data/catalog.json              # at most once a day
cp data/extra_prices.example.json data/extra_prices.json     # add your own prices for what TCGplayer lacks
python -m engine.export_app ios/AuctionHelper/prices.json    # the price list the app uses
python report.py                                             # rates four recorded auctions
```

Then, on a Mac with Xcode 27 and an iPhone on iOS 27:

1. Open `ios/AuctionHelper.xcodeproj`. Under Signing & Capabilities, choose your team and a unique bundle identifier.
2. Connect the iPhone, turn on Developer Mode if asked, and press Run.
3. Follow the steps in the app. Start asks to share the whole screen, then opens the floating window.

The app refreshes TCGplayer prices itself. Prices you add by hand don't refresh.

### Tests

```sh
pip install pytest && python -m pytest
cd ios && swift test
```

Tests that check exact prices need the price list of one particular day, so they are skipped without it.
The rest run anywhere, and on every push.

## Project structure

```
engine/   parse.py reads the list, match.py finds products, value.py rates the bet
ios/      the app, and its Swift tests
tests/    Python tests, titles from real auctions, and the stress tests
data/     Pokémon names, and an example of hand-entered prices
```

---

A personal project, not affiliated with or endorsed by TikTok, Nintendo, The Pokémon Company, TCGplayer or PriceCharting.
