"""The hand-written facts of build_stars.py: the age of well-known stars, the solar system, and the
objects that are not stars.

The values are from the English Wikipedia, read on 2026-12-20, and from the papers that it cites (in
the comments). A value with a weak source, or with sources that disagree, is not here. A fact is a
pair: a label and a short text. The apps show the texts as they are.
"""

# The age of stars, by the proper name in d3-celestial.
STAR_AGES = {
    "Sirius": "about 240 million years",  # Bond et al.: 242 +- 5 Myr
    "Rigil Kentaurus": "5 to 6.5 billion years",  # asteroseismology: 4.85 to 6.52 Gyr
    "Toliman": "5 to 6.5 billion years",  # the same system
    "Arcturus": "about 7 billion years",  # Ramirez & Allende Prieto 2011: 7.1 +1.5 -1.2 Gyr
    "Vega": "about 700 million years",  # Monnier et al. 2012
    "Capella": "about 600 million years",  # Torres et al. 2015: 590 to 650 Myr
    "Rigel": "about 8 million years",  # Przybilla et al. 2006
    "Procyon": "about 1.9 billion years",  # Liebert et al. 2013
    "Betelgeuse": "8 to 14 million years",  # Dolan et al. 2016, Neuhaeuser et al. 2022
    "Altair": "about 90 million years",  # Rieutord et al. 2024: 88 +- 10 Myr
    "Aldebaran": "about 6.4 billion years",  # Farr et al. 2018
    "Antares": "12 to 16 million years",  # Neuhaeuser et al. 2022
    "Pollux": "about 1.2 billion years",  # Hatzes et al. 2012: 0.9 to 1.7 Gyr
    "Fomalhaut": "about 440 million years",  # Mamajek 2012
    "Deneb": "about 10 million years",  # Nurmakhametova et al. 2026
    "Regulus": "more than 1 billion years",  # Rappaport et al. 2009
    "Castor": "about 290 million years",  # Torres et al. 2022
    "Algol": "about 570 million years",  # Soederhjelm 1975
    "Achernar": "about 60 million years",  # Kervella et al. 2008
}

SYSTEM_AGE = ["Age", "about 4.6 billion years"]

# The facts of the things without a catalogue, by the name that the apps show.
FACTS = {
    "Sun": [
        ["Distance", "150 million km, 8 minutes for its light"],
        ["Size", "1.39 million km, 109 times as wide as the Earth"],
        SYSTEM_AGE,
    ],
    "Moon": [
        ["Distance", "about 384,000 km"],
        ["Size", "3,474 km, a quarter as wide as the Earth"],
        ["Age", "about 4.4 billion years"],
    ],
    "Mercury": [
        ["From the Sun", "58 million km"],
        ["Size", "4,880 km, 0.4 times as wide as the Earth"],
        ["Its year", "88 days"],
        SYSTEM_AGE,
    ],
    "Venus": [
        ["From the Sun", "108 million km"],
        ["Size", "12,104 km, almost as wide as the Earth"],
        ["Its year", "225 days"],
        SYSTEM_AGE,
    ],
    "Mars": [
        ["From the Sun", "228 million km"],
        ["Size", "6,779 km, half as wide as the Earth"],
        ["Its year", "687 days"],
        SYSTEM_AGE,
    ],
    "Jupiter": [
        ["From the Sun", "778 million km"],
        ["Size", "139,800 km, 11 times as wide as the Earth"],
        ["Its year", "11.9 years"],
        SYSTEM_AGE,
    ],
    "Saturn": [
        ["From the Sun", "1.43 billion km"],
        ["Size", "116,500 km, 9 times as wide as the Earth"],
        ["Its year", "29.4 years"],
        SYSTEM_AGE,
    ],
    "Uranus": [
        ["From the Sun", "2.87 billion km"],
        ["Size", "50,700 km, 4 times as wide as the Earth"],
        ["Its year", "84 years"],
        SYSTEM_AGE,
    ],
    "Neptune": [
        ["From the Sun", "4.5 billion km"],
        ["Size", "49,200 km, 4 times as wide as the Earth"],
        ["Its year", "165 years"],
        SYSTEM_AGE,
    ],
    "Center of the Milky Way": [
        ["Distance", "about 27,000 light years"],  # GRAVITY: 26,996 +- 33
        ["In the middle", "a black hole with the mass of 4.3 million Suns"],
    ],
}


def thing(id, name, kind, con, ra, dec, mag, size, *facts):
    """An object: the position (J2000, degrees), the magnitude, and the largest width in degrees."""
    return {
        "id": id,
        "name": name,
        "kind": kind,
        "con": con,
        "ra": ra,
        "dec": dec,
        "mag": mag,
        "size": size,
        "facts": [list(f) for f in facts],
    }


# The galaxies, nebulae, and star clusters that the eye can see, the brightest ones of the sky.
# fmt: off
OBJECTS = [
    thing("LMC", "Large Magellanic Cloud", "Galaxy", "Dor", 80.89, -69.76, 0.13, 10.75,
          ("Distance", "about 163,000 light years"), ("Size", "about 32,000 light years")),
    thing("Mel 25", "Hyades", "Star cluster", "Tau", 66.75, 15.87, 0.5, 5.5,
          ("Distance", "about 153 light years"), ("Age", "about 625 million years")),
    thing("NGC 3372", "Carina Nebula", "Nebula", "Car", 161.29, -59.87, 1.0, 2.0,
          ("Distance", "about 8,500 light years"), ("Size", "about 460 light years")),
    thing("M45", "Pleiades", "Star cluster", "Tau", 56.66, 24.18, 1.6, 2.0,
          ("Distance", "about 440 light years"), ("Size", "about 40 light years"),
          ("Age", "about 125 million years")),
    thing("NGC 292", "Small Magellanic Cloud", "Galaxy", "Tuc", 13.19, -72.83, 2.7, 5.33,
          ("Distance", "about 204,000 light years"), ("Size", "about 19,000 light years")),
    thing("M7", "Ptolemy Cluster", "Star cluster", "Sco", 268.46, -34.79, 3.3, 1.33,
          ("Distance", "about 980 light years"), ("Size", "about 50 light years"),
          ("Age", "about 200 million years")),
    thing("M31", "Andromeda Galaxy", "Galaxy", "And", 10.68, 41.27, 3.44, 3.17,
          ("Distance", "about 2.5 million light years"), ("Size", "about 152,000 light years")),
    thing("M44", "Beehive Cluster", "Star cluster", "Cnc", 130.10, 19.67, 3.7, 1.58,
          ("Distance", "about 610 light years"), ("Size", "about 23 light years"),
          ("Age", "600 to 700 million years")),
    thing("NGC 869", "Double Cluster", "Star cluster", "Per", 35.00, 57.13, 3.7, 1.0,
          ("Distance", "about 7,500 light years"), ("Age", "about 14 million years")),
    thing("NGC 5139", "Omega Centauri", "Star cluster", "Cen", 201.70, -47.48, 3.9, 0.61,
          ("Distance", "about 16,000 light years"), ("Age", "about 12 billion years")),
    thing("M42", "Orion Nebula", "Nebula", "Ori", 83.82, -5.39, 4.0, 1.08,
          ("Distance", "about 1,300 light years"), ("Size", "about 25 light years"),
          ("What happens there", "new stars form")),
    thing("NGC 104", "47 Tucanae", "Star cluster", "Tuc", 6.02, -72.08, 4.09, 0.73,
          ("Distance", "about 14,500 light years"), ("Age", "about 13 billion years")),
    thing("M6", "Butterfly Cluster", "Star cluster", "Sco", 265.03, -32.22, 4.2, 0.42,
          ("Distance", "about 1,600 light years"), ("Size", "about 12 light years"),
          ("Age", "about 94 million years")),
    thing("M8", "Lagoon Nebula", "Nebula", "Sgr", 270.90, -24.39, 4.6, 1.5,
          ("Distance", "about 4,100 light years"), ("Size", "about 110 light years")),
    thing("M13", "Hercules Cluster", "Star cluster", "Her", 250.42, 36.46, 5.8, 0.33,
          ("Distance", "about 24,000 light years"), ("Size", "about 170 light years"),
          ("Age", "about 12 billion years")),
]
# fmt: on
