"""Prize rows as sellers titled them in real auctions, December 2026.

Seller and buyer names are left out, and a seller's own pack has a made-up name.

Each row: title as shown, left, shipping, expected product name(s) picked by hand.
A None means the title alone does not settle the product, so it must be flagged.
"""
AUCTION_A = {"available": 222, "total": 360, "bid": 60, "rows": [
 ("30TH CELEBRATION BOOSTER PACK", 115, 4.85, ["30th Celebration Booster Pack"]),
 ("PRISMATIC EVOLUTIONS FIGURE COLLE…", 5, 7.99, ["Prismatic Evolutions Premium Figure Collection"]),
 ("30TH CELEBRATION ELITE TRAINER BOX…", 1, 7.99, None),
 ("PRISMATIC EVOLUTIONS ELITE TRAINER…", 1, 7.99, None),
 ("DESTINED RIVALS ELITE TRAINER BOX…", 1, 7.99, None),
 ("CHAOS RISING ELITE TRAINER BOX", 1, 7.99, ["Chaos Rising Elite Trainer Box"]),
 ("(2X UPC LOT) 30TH DAY/NIGHT BUNDLE…", 4, 7.99, ["30th Celebration Ultra-Premium Collection [Day]", "30th Celebration Ultra-Premium Collection [Night]"]),
 ("30TH CELEBRATION EX BOX (RANDOM…", 6, 7.99, ["30th Celebration Sylveon ex Box", "30th Celebration Greninja ex Box"]),
 ("30TH CELEBRATION FIGURE COLLECTIO…", 3, 7.99, ["30th Celebration Figure Collection [Mew]", "30th Celebration Figure Collection [Mewtwo]"]),
 ("SERIES 1 FIRST PARTNER BOX", 8, 7.99, ["First Partner Illustration Collection (Series 1)"]),
 ("GEM 5 BOOSTER BOX", 8, 7.99, ["Gem Pack Vol 5 Booster Box"]),
 ("(10X ETB LOT) DESTINED RIVALS ETB BU…", 3, 7.99, ["Destined Rivals Elite Trainer Box"]),
 ("(2X SPC LOT) PRISMATIC SPC BUNDLE…", 3, 7.99, ["Prismatic Evolutions Super-Premium Collection"]),
 ("ASCENDED HEROES ELITE TRAINER BOX…", 2, 7.99, None),
 ("3X CHAOS RISING BOOSTER PACKS", 7, 7.99, ["Chaos Rising Booster Pack"]),
 ("3X PITCH BLACK BOOSTER PACKS", 8, 7.99, ["Pitch Black Booster Pack"]),
 ("CHAOS RISING BOOSTER BUNDLE", 6, 7.99, ["Chaos Rising Booster Bundle"]),
 ("30TH CELEBRATION MINI TIN (RANDOM…", 9, 7.99, ["30th Celebration Mini Tin [Espeon]", "30th Celebration Mini Tin [Mewtwo]"]),
 ("LUCARIO/GARDEVOIR MAR PROMO SET…", 7, 7.99, None),
 ("2X ASCENDED HEROES BOOSTER PACK…", 8, 7.99, ["Ascended Heroes Booster Pack"]),
 ("3X DELTA REIGN BOOSTER PACKS", 8, 7.99, ["Delta Reign Booster Pack"]),
 ("30TH CELEBRATION POSTER COLLECTI…", 8, 7.99, ["30th Celebration Poster Collection"]),
]}
VG = ("SEALED VAN GOGH PIKACHU", 1, 4.79, ["Pikachu with Grey Felt Hat"])
AUCTION_B = {"available": 382, "total": 400, "bid": 45, "rows": [
 ("RESHIRAM & CHARIZARD GX TAG TEAM…", 1, 4.79, None),
 ("MAGIKARP 30TH CC #203", 1, 4.79, ["Magikarp"]),
 ("DRAGONITE EX #106", 1, 4.79, ["Dragonite EX (Full Art)"]),
 ("ZEKROM EX BWR", 1, 4.79, ["Zekrom ex - 172/086"]),
 ("RAYQUAZA EX #75", 1, 4.79, ["Rayquaza EX (75)"]),
 ("PSA 10 DARK DRAGONITE #149", 1, 4.79, ["Dark Dragonite"]),
 VG, VG, VG, VG,
 ("PSA 8 HOUNDOOM AQUAPOLIS #H11", 1, 4.79, ["Houndoom"]),
 ("RESHIRAM BWR", 1, 4.79, ["Reshiram ex - 173/086"]),
 ("GIRATINA VSTAR GG69", 1, 4.79, ["Giratina VSTAR (Secret)"]),
 ("GEM VOLUME 6 BOOSTER PACK CH", 178, 4.79, ["Gem Pack Vol 6 Booster Pack"]),
 ("GEM VOLUME 6 BOOSTER PACK CH", 185, 4.79, ["Gem Pack Vol 6 Booster Pack"]),
 ("PIKACHU 30TH SIR #150", 1, 4.79, ["Pikachu ex - 150/128"]),
 ("PSA 10 DRAGONITE V #192", 1, 4.79, ["Dragonite V (Alternate Full Art)"]),
 ("PSA 10 GIRATINA VSTAR GG69", 1, 4.79, ["Giratina VSTAR (Secret)"]),
 ("RAYQUAZA V ALTERNATE ART #194", 1, 4.79, ["Rayquaza V (Alternate Full Art)"]),
 ("MEGA RAYQUAZA EX #98", 1, 4.79, ["M Rayquaza EX (Shiny Full Art)"]),
 ("SEALED PIKACHU DAY UPC PROMO", 1, 4.79, None),
], "sold": [("GEM VOLUME 6 BOOSTER PACK CH", 18)]}


# First test on the phone (2026-12-23), in the order the rows were read. The app then
# counted 1,969 prizes instead of 250 because one misread title repeated the whole screen.
PHONE = {"available": 250, "rows": {
    "P": ("Prismatic Super Premium Collection", 4, 7.74),
    "N": ("(NIGHT) 30th Celebration UPC", 16, 7.74),
    "S": ("Sword & Shield Ultra Premium Collection", 5, 7.74),
    "V": ("Vaporeon Terastal Gathering Coin Set", 20, 3.99),
    "L": ("Leafeon Terastal Gathering Coin Set", 20, 3.99),
    "F": ("Flareon Terastal Gathering Coin Set", 20, 3.99),
    "M": ("151 Magnet Blind Box", 20, 3.99),
    "K": ("2x Pitch Black Pack", 10, 3.99),
    "O": ("2x Perfect Order Pack", 10, 3.99),
    "G": ("Gem V.6 Pack", 125, 3.99),
}, "frames": [  # a pair is (prize, what was read instead)
    "NSVLF", "PNSVL", [("P", "rrismatic super Fremium conection"), *"NSVLF"],
    [("N", "(NIonI) svin celepration vrc"), *"SVLFM"], "SVLM", "SLFM", "VLMK", "VLFMKOG",
    [("F", "Flareon lerastal Gatnering Coin set"), *"MKOG"],
    [("L", "Leateon lerastal Gatnering coin set"), *"FMKOG"], "VFMK", "SVLFMK", "NSLF",
    [("P", "IIIVII"), *"NSVLF"], [("P", "гпsпauс svpei гтепоm cопеcuоn"), *"NVLF"], "PNSL", "NSVFM",
    [("L", "Lcarcon rcrastai vauiciну vvnı vct"), *"FMKOG"],
    [("V", "тоrиоtиı оutiorну cvнi cot"), *"LFMKO"],
]}

# A $1 starting bid. Hydreigon sold next, for $13.
_ONE = [("Pikachu173/165", ["Pikachu"]), ("Team Rocket's Crobat ex234/182", ["Team Rocket's Crobat ex"]),
        ("Hydreigon ex169/086", ["Hydreigon ex"]), ("Eevee188/167", ["Eevee"]),
        ("Zamazenta VGG54/GG70", ["Zamazenta V"]), ("Tirtouga106/086", ["Tirtouga"]),
        ("Alolan Exeggutor ex242/191", ["Alolan Exeggutor ex"]), ("Iron Hands ex154/131", ["Iron Hands ex"]),
        ("Prismatic Evolutions Booster Bundle", ["Prismatic Evolutions Booster Bundle"])]
AUCTION_C = {"available": 143, "total": 400, "bid": 1, "rows": [
    *((t, 1, 6.62, e) for t, e in _ONE),
    ("Phantasmal Flames Booster Bundle", 2, 6.62, ["Phantasmal Flames Booster Bundle"]),
    ("Gem 6 Pack", 31, 6.62, ["Gem Pack Vol 6 Booster Pack"]),
    ("Chasing Glory Together Pack", 35, 6.62, ["Chasing Glory Together Booster Pack"]),
    ("30th Celebration ETB", 1, 6.62, ["30th Celebration Elite Trainer Box"]),
    ("Zorvex Singles Pack", 65, 6.62, None),  # the seller's own mystery pack
], "closes": [  # winning bids, newest first
    11, 11, 11, 11, 11, 12, 12, 11, 10, 11, 12, 10, 11, 10, 8, 12, 7, 9, 7, 6, 6, 7, 8, 7, 6, 6, 6, 6, 6,
    8, 2, 6, 1, 6, 4, 8, 8, 7, 9, 3, 1, 10, 10, 9, 9, 9, 9, 9, 10, 10, 2, 9, 9, 9, 9, 11, 10, 9, 7, 10, 10, 12, 11]}
# The AUCTION_A auction again, two hours later and nearly empty.
AUCTION_A_LATE = {"available": 14, "total": 360, "bid": 60, "rows": [
    ("30TH CELEBRATION BOOSTER PACK", 10, 4.85, ["30th Celebration Booster Pack"]),
    ("30TH CELEBRATION EX BOX (RANDOM…", 2, 7.99, ["30th Celebration Sylveon ex Box", "30th Celebration Greninja ex Box"]),
    ("3X CHAOS RISING BOOSTER PACKS", 1, 7.99, ["Chaos Rising Booster Pack"]),
    ("LUCARIO/GARDEVOIR MAR PROMO SET…", 1, 7.99, None),
], "closes": [62, 64, 59, 57, 52, 41, 47, 57, 62, 59, 57, 56, 54, 42, 47, 52, 54, 51, 52, 54, 55, 56, 55, 55]}

# Second test on the phone (2026-12-23), stray marks included.
PHONE_2 = {"available": 126, "bid": 1, "rows": [
    ("Prismatic Evolutions SPC", 3, 7.74, ["Prismatic Evolutions Super-Premium Collection"]),
    ("30th Celebration UPC [Night]", 3, 7.74, ["30th Celebration Ultra-Premium Collection [Night]"]),
    ("Gem 4 Booster Pack", 25, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("30th Celebration UPC [Day]", 6, 7.74, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("Chaos Rising ETB'", 4, 7.74, ["Chaos Rising Elite Trainer Box"]),
    ("Exclusive Chinese Gem 4 Booster Pack", 23, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("Ascended Heroes Booster Pack", 5, 3.99, ["Ascended Heroes Booster Pack"]),
    ("2X Pitch Black Booster Pack'", 3, 4.29, ["Pitch Black Booster Pack"]),
    ("CN Gem 4 Booster Pack", 24, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("2X Delta Reign Booster Pack", 1, 4.29, ["Delta Reign Booster Pack"]),
    ("2X Chaos Rising Booster Pack", 4, 4.29, ["Chaos Rising Booster Pack"]),
    ("• Exclusive Gem 4 Booster Pack", 25, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
]}

# Fourth test on the phone (2026-12-23). Shipping was not in the results, so 6.5 is an average.
PHONE_4 = {"available": 263, "bid": 25, "rows": [
    ("151 Booster Bundle", 6, 6.5, ["151 Booster Bundle"]),
    ("Delta Reign Booster Box", 8, 6.5, ["Delta Reign Booster Box"]),
    ("30th Celebrations Booster BUNDLE", 10, 6.5, ["30th Celebration Booster Bundle"]),
    ("1x 30th Celebration Booster PACK", 17, 6.5, ["30th Celebration Booster Pack"]),
    ("Ascended Heroes Booster Bundle", 10, 6.5, ["Ascended Heroes Booster Bundle"]),
    ("2x Delta Reign Booster PACK", 16, 6.5, ["Delta Reign Booster Pack"]),
    ("Terastal Gathering Coin Set", 18, 6.5, ["Terastal Gathering Coin Set"]),
    ("Delta Reign Booster bundle", 29, 6.5, ["Delta Reign Booster Bundle"]),
    ("2x Terastal Gathering Booster Pack", 15, 6.5, ["Terastal Gathering Booster Pack"]),
    ("Chasing Glory Chinese Booster Pack", 134, 6.5, ["Chasing Glory Together Booster Pack"]),
], "closes": [25, 27, 25, 25, 25, 25, 25, 25]}

# Fifth phone test: 33 cheap packs and one Japanese box worth more than the rest together.
PHONE_5 = {"available": 53, "closes": [22, 26, 30, 28, 28, 28], "rows": [
    ("Eevee Heros Booster Box JP", 1, 7.74, ["Eevee Heroes Booster Box"]),
    ("Astral Radiance Sleeve Pack", 2, 4.29, ["Astral Radiance Sleeved Booster Pack"]),
    ("Obsidian Flames Sleeve Pack", 3, 4.29, ["Obsidian Flames Sleeved Booster Pack"]),
    ("Twilight Masquerade Sleeve Pack", 1, 4.29, ["Twilight Masquerade Sleeved Booster Pack"]),
    ("Chilling Reign Sleeve Pack", 3, 4.29, ["Chilling Reign Sleeved Booster Pack"]),
    ("Destined Rivals Sleeve Pack", 4, 4.29, ["Destined Rivals Sleeved Booster Pack"]),
    ("Evolving Skies Booster Pack", 2, 4.29, ["Evolving Skies Booster Pack"]),
    ("Brilliant Stars Sleeve Pack", 1, 4.29, ["Brilliant Stars Sleeved Booster Pack"]),
    ("Paldean Fates Tech Sticker Collection", 1, 4.29, ["Paldean Fates Tech Sticker Collection"]),
    ("2 Pack Blister [Tornadus, Thundurus", 1, 4.29, ["2 Pack Blister [Tornadus, Thundurus & Landorus]"]),
    ("Unbroken Bonds Sleeve Pack", 1, 4.29, ["Unbroken Bonds Booster Pack"]),
    ("Gem Vol. 6 Pack", 33, 4.29, ["Gem Pack Vol 6 Booster Pack"]),
]}

# Sixth phone test.
PHONE_6 = {"available": 77, "closes": [35, 35, 35, 35, 35, 35, 42], "rows": [
    ("Prismatic Evolutions SPC", 1, 7.74, ["Prismatic Evolutions Super-Premium Collection"]),
    ("30th Celebration UPC [Night]", 1, 7.74, ["30th Celebration Ultra-Premium Collection [Night]"]),
    ("Gem 4 Booster Pack", 14, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("30th Celebration UPC [Day]", 3, 7.74, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("Chaos Rising ETB", 4, 7.74, ["Chaos Rising Elite Trainer Box"]),
    ("Exclusive Chinese Gem 4 Booster Pack", 15, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("Ascended Heroes Booster Pack", 4, 3.99, ["Ascended Heroes Booster Pack"]),
    ("2X Pitch Black Booster Pack", 2, 4.29, ["Pitch Black Booster Pack"]),
    ("CN Gem 4 Booster Pack", 16, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("Exclusive Gem 4 Booster Pack", 15, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("2X Chaos Rising Booster Pack", 2, 4.29, ["Chaos Rising Booster Pack"]),
]}

# Seventh phone test: older premium boxes, titles cut off without a "…", a slip and a split word.
PHONE_7 = {"available": 69, "closes": [27, 29, 27, 29, 29, 29, 27, 27], "rows": [
    ("Ascended Heroes Deluxe P in Collecti", 2, 4.29, ["Ascended Heroes First Partners Deluxe Pin Collection"]),
    ("Lucairo VSTAR Premium Collection", 1, 4.29, ["Lucario VSTAR Premium Collection"]),
    ("1x Gem Booster Pack", 10, 3.99, ["Gem Pack Vol"]),
    ("Pokemon GO Special Collection", 2, 4.29, ["Pokemon GO Special Collection"]),
    ("2x Phantasmal Sleeved Packs", 5, 3.99, ["Phantasmal Flames Sleeved Booster Pack"]),
    ("30th Mini Tin", 2, 3.99, ["30th Celebration Mini Tin"]),
    ("Origin Forme Palkia VSTAR Premium C", 1, 4.29, ["Origin Forme Palkia VSTAR Premium Collection"]),
    ("1x Chinese Booster Pack", 14, 3.99, ["Booster Pack"]),
    ("151 Alakazam Ex Collection", 1, 4.29, ["151: Alakazam ex Collection"]),
    ("Glaceon VSTAR Special Collection", 1, 4.29, ["Glaceon VSTAR Special Collection"]),
    ("2x Twilight Packs", 1, 3.99, ["Twilight Masquerade Booster Pack"]),
    ("Vaporeon VMAX Premium Collection", 1, 4.29, ["Vaporeon VMAX Premium Collection"]),
    ("1x Random Pack (CN/KR)", 15, 3.99, ["Mystery pack"]),
    ("Blastoise VMAX Premium Collection", 1, 4.29, ["Blastoise"]),
    ("1x Gem Pack", 10, 3.99, ["Gem Pack Vol"]),
    ("Champion's Path Marnie Premium Coll", 1, 4.29, ["Champion's Path Premium Collection [Marnie]"]),
    ("Mega Charizard X Tin", 1, 4.29, ["Mega Charizard X"]),
]}

# Eighth phone test: a box sold as imperfect, and another name for 30th Celebration.
PHONE_8 = {"available": 129, "closes": [35, 35, 35, 33, 33, 33, 35, 35, 35, 35, 35, 35, 35, 41, 38], "rows": [
    ("2X Prismatic Evolutions SPC", 2, 7.74, ["Prismatic Evolutions Super-Premium Collection"]),
    ("Prismatic Evolutions SPC", 2, 7.74, ["Prismatic Evolutions Super-Premium Collection"]),
    ("30th Celebration UPC [Night]", 1, 7.74, ["30th Celebration Ultra-Premium Collection [Night]"]),
    ("Gem 4 Booster Pack", 23, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("30th Celebration UPC [Day] (Imperfec…", 1, 7.74, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("Chaos Rising ETB", 4, 7.74, ["Chaos Rising Elite Trainer Box"]),
    ("30th Anniversary ETB", 2, 7.74, ["30th Celebration Elite Trainer Box"]),
    ("Ascended Heroes Booster Pack", 10, 3.99, ["Ascended Heroes Booster Pack"]),
    ("Exclusive Chinese Gem 4 Booster Pack", 21, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("2X Pitch Black Booster Pack", 5, 4.29, ["Pitch Black Booster Pack"]),
    ("CN Gem 4 Booster Pack", 24, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("2X Delta Reign Booster Pack", 7, 4.29, ["Delta Reign Booster Pack"]),
    ("2X Chaos Rising Booster Pack", 9, 4.29, ["Chaos Rising Booster Pack"]),
    ("Exclusive Gem 4 Booster Pack", 18, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
]}

# Ninth phone test: free shipping, Korean packs, a case sold by the pack, and Cyrillic look-alikes in "30TH".
PHONE_9 = {"available": 369, "closes": [20, 20, 23, 22, 23, 22, 20, 20, 20, 20], "rows": [
    ("HALF CASE OF INFERNO X -400 (KR)PACKS", 2, 0, ["Inferno X Booster Pack (Korean Inferno X)"]),
    ("(ETB) DESTINED RIVALS", 3, 0, ["Destined Rivals Elite Trainer Box"]),
    ("(ETB) PERFECT ORDER (SLIGHT TEAR))", 2, 0, ["Perfect Order Elite Trainer Box"]),
    ("(ETB) PRISMATIC (SMALL TEAR)", 2, 0, ["Prismatic Evolutions Elite Trainer Box"]),
    ("(ETB) PHANTASMAL FLAMES (SLIGHT TEAR))", 5, 0, ["Phantasmal Flames Elite Trainer Box"]),
    ("(ETB) ASCENDED HEROES (SMALL TEAR))", 2, 0, ["Ascended Heroes Elite Trainer Box"]),
    ("MEGA BRAVE KR PACK", 104, 0, ["Mega Brave Booster Pack (Korean Mega Brave)"]),
    ("(ETB) CHAOS RISING(SMALL TEAR)", 1, 0, ["Chaos Rising Elite Trainer Box"]),
    ("MEGA SYMPHONY KR PACK", 63, 0, ["Mega Symphonia Booster Pack (Korean Mega Symphonia)"]),
    ("ABYSS EYE KR PACK", 63, 0, ["Abyss Eye Booster Pack (Korean Abyss Eye)"]),
    ("PRISMATIC SP COLLECTION", 1, 0, ["Prismatic Evolutions Super-Premium Collection"]),
    ("30th Celebration ETB", 4, 0, ["30th Celebration Elite Trainer Box"]),
    ("30th Celebration Poster Collection", 10, 0, ["30th Celebration Poster Collection"]),
    ("З0ТH Celebration ULTRA PREMIUM COLLECTI", 1, 0, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("HEAT WAVE ARENA KR PACK", 95, 0, ["Heat Wave Arena Booster Pack (Korean Heat Wave Arena)"]),
    ("З0ТH Celebration ULTRA PREMIUM COLLECTI", 1, 0, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("GEM 7 SEALED BOX", 5, 0, ["Gem Pack Vol 7 Booster Box"]),
    ("PALDEA EVOLVED (ETB)", 5, 0, ["Paldea Evolved Elite Trainer Box"]),
]}

# Tenth phone test: "V4" for volume 4, "PKC" for Pokemon Center, two Chinese gift products, and two missed sales.
PHONE_10 = {"available": 144, "closes": [40, 43, 46, 40, 40, 40, 40, 40, 40, 43, 40], "rows": [
    ("Gem V.4 Pack", 57, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
    ("NIGHT} 30th Celebration UPC (Imperfect)", 5, 7.74, ["30th Celebration Ultra-Premium Collection [Night]"]),
    ("151 Ultra Premium Collection", 3, 7.74, ["151 Ultra-Premium Collection"]),
    ("PKC} Fusion Strike Elite Trainer Box", 2, 7.74, ["Fusion Strike Pokemon Center Elite Trainer Box"]),
    ("Champion's Path Elite Trainer Box", 1, 7.74, ["Champion's Path Elite Trainer Box"]),
    ("151 ELite Trainer Box", 1, 7.74, ["151 Elite Trainer Box"]),
    ("30th Celebration Elite Trainer Box", 2, 7.74, ["30th Celebration Elite Trainer Box"]),
    ("Prismatic Evolution Poster Collection", 1, 4.29, ["Prismatic Evolutions Poster Collection"]),
    ("Mid-Autumn Gift Box 2026", 8, 4.29, ["Mid-Autumn Festival Gift Box 2026"]),
    ("151 Magnet Blind Box", 8, 4.29, ["Collect 151 Puzzle Refrigerator Magnet Blind Box"]),
    ("Gem V4 Pack", 56, 3.99, ["Gem Pack Vol 4 Booster Pack"]),
]}

# Eleventh phone test: damaged boxes, a flaw note cut off, and a half case whose title ends before "packs".
PHONE_11 = {"available": 348, "closes": [15] * 12 + [18, 18, 17, 17, 17, 15, 17, 15, 15, 15], "rows": [
    ("(ETB) DESTINED RIVALS", 3, 0, ["Destined Rivals Elite Trainer Box"]),
    ("(ETB) PHANTASMAL FLAMES (DAMAGED)", 1, 0, ["Phantasmal Flames Elite Trainer Box"]),
    ("(ETB) CHAOS RISING (DAMAGED)", 1, 0, ["Chaos Rising Elite Trainer Box"]),
    ("MEGA BRAVE KR PACK", 101, 0, ["Mega Brave Booster Pack (Korean Mega Brave)"]),
    ("MEGA SYMPHONY KR PACK", 69, 0, ["Mega Symphonia Booster Pack (Korean Mega Symphonia)"]),
    ("PRISMATIC SP COLLECTION", 4, 0, ["Prismatic Evolutions Super-Premium Collection"]),
    ("30th Celebration ETB", 3, 0, ["30th Celebration Elite Trainer Box"]),
    ("30th Celebration Poster Collection", 10, 0, ["30th Celebration Poster Collection"]),
    ("З0ТH Celebration ULTRA PREMIUM COLLECTI", 3, 0, ["30th Celebration Ultra-Premium Collection [Day]"]),
    ("HEAT WAVE ARENA KR PACK", 103, 0, ["Heat Wave Arena Booster Pack (Korean Heat Wave Arena)"]),
    ("151 POSTER COLLECTION (SLIGHT CORNER D", 2, 0, ["151 Poster Collection"]),
    ("GEM 7 BOOSTER BOX", 8, 0, ["Gem Pack Vol 7 Booster Box"]),
    ("HALF CASE OF SEALED HEAT WAVE KR - 450", 1, 0, ["Heat Wave Arena Booster Pack (Korean Heat Wave Arena)"]),
    ("PALDEA EVOLVED ETB", 2, 0, ["Paldea Evolved Elite Trainer Box"]),
    ("ABYSS EYE KR PACK", 37, 0, ["Abyss Eye Booster Pack (Korean Abyss Eye)"]),
]}

# Twelfth phone test: raw and graded single cards among Gem packs.
PHONE_12 = {"available": 366, "closes": [39] * 4 + [45] + [39] * 8, "rows": [
    ("MEW 30TH FUR #158", 1, 4.79, ["Mew ex - 158/128"]),
    ("MEWTWO 30TH SIR #151", 1, 4.79, ["Mewtwo ex - 151/128"]),
    ("MEW 30TH SIR #152", 1, 4.79, ["Mew ex - 152/128"]),
    ("PSA 10 SYLVEON VMAX #212", 1, 4.79, ["Sylveon VMAX (Alternate Art Secret) (Evolving Skies)"]),
    ("PSA 1 GOLD STAR MEW #101", 1, 4.79, ["Mew Star (Delta Species) (EX Dragon Frontiers)"]),
    ("PSA 7 MEW EX HOLO #100", 1, 4.79, ["Mew ex (EX Holon Phantoms)"]),
    ("PSA 1 GOLD STAR VAPOREON # 102", 1, 4.79, ["Vaporeon Star (EX Power Keepers)"]),
    ("PSA 10 ESPEON VMAX #270", 1, 4.79, ["Espeon VMAX (Alternate Art Secret) (Fusion Strike)"]),
    ("MEWTWO GX #78", 1, 4.79, ["Mewtwo GX (Secret Shining)"]),
    ("SYLVEON VMAX #212", 1, 4.79, ["Sylveon VMAX (Alternate Art Secret) (SWSH07"]),
    ("GEM VOLUME 6 BOOSTER PACK CH", 168, 4.79, ["Gem Pack Vol 6 Booster Pack"]),
    ("ESPEON EX SIR #155", 1, 4.79, ["Espeon ex - 155/131"]),
    ("O MEW EX #232", 1, 4.79, ["Mew ex - 232/091"]),
    ("UMBREON VMAX #215", 1, 4.79, ["Umbreon VMAX (Alternate Art Secret)"]),
    ("SYLVEON EX SIR #156", 1, 4.79, ["Sylveon ex - 156/131"]),
    ("ESPEON VMAX #270", 1, 4.79, ["Espeon VMAX (Alternate Art Secret) (SWSH08"]),
    ("JOLTEON V SWSH183", 1, 4.79, ["Jolteon V - SWSH183"]),
    ("SYLVEON EX 30TH SIR #153", 1, 4.79, ["Sylveon ex - 153/128"]),
    ("SEALED UMBREON EX 30TH UPC PROM", 1, 4.79, ["Umbreon ex - 110 (30th Celebration)"]),
    ("EEVEE EX PROMO #174", 1, 4.79, ["Eevee ex - 174"]),
    ("GEM VOLUME 6 BOOSTER PACK CH", 179, 4.79, ["Gem Pack Vol 6 Booster Pack"]),
]}
