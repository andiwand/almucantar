# The star data

`stars.json` is the sky of Sternstunde: 5080 stars down to magnitude 6.0 (and the fainter stars of
the constellation lines), 492 proper names, the lines and names of the 89 parts of the 88
constellations (Serpens has two parts), the distances of 4804 stars, 15 galaxies, nebulae, and star
clusters, and a few facts (age, size) of well-known things.

Do not edit it by hand. `scripts/stars/build_stars.py` makes it, and its docstring describes the
format. The facts that are written by hand are in `scripts/stars/facts.py`, with their sources.

`facts-cases.json` comes from the same script. It has stars with the texts that each app must
calculate from them (`star_facts` in the script), for the tests of each platform.

## Sources and licenses

- **Stars:** the Yale Bright Star Catalogue, 5th revised edition (Hoffleit D., Warren Jr W.H.,
  Astronomical Data Center, NSSDC/ADC, 1991; VizieR V/50), from the copy at
  <http://tdc-www.harvard.edu/catalogs/bsc5.html>. The catalogue has no license file. The ADC
  allows the distribution with a program and asks for the acknowledgement of the ADC and of the
  authors (an answer of the ADC, quoted in the copyright file of the Debian package `yale`).
- **Distances:** the parallaxes of the Hipparcos satellite (ESA), in the new reduction of F. van
  Leeuwen (2007, VizieR I/311), with the HD numbers of the Hipparcos catalogue (ESA 1997, VizieR
  I/239), from the mirror of VizieR at the CfA. A distance with an error above 20 % is not used.
  **Not for commercial use:** ESA distributes the Hipparcos catalogue under
  [CC BY-NC 3.0 IGO](https://creativecommons.org/licenses/by-nc/3.0/igo/) with the line "Credit: ESA"
  ([terms](https://cosmos.esa.int/web/esdc/terms-and-conditions)). The new reduction has no license
  of its own in VizieR or on the page of ESA, so we use it under the same terms. They apply to the
  column `ly` of `stars.json` and to the values in `facts-cases.json`. For a commercial use, ask ESA
  (<data.licences@esa.int>) or set the column to 0: the apps then say "not measured well".
- **Galaxies, nebulae, star clusters, and ages:** the values of the papers that the English Wikipedia
  cites, read on 2026-12-20. They are single numbers, written as our own texts.
- **Constellation lines, constellation names, and star names:** d3-celestial, tag `v0.7.32`,
  Copyright (c) 2015, Olaf Frohn, under the BSD 3-Clause License. The lines are matched to the
  stars of the catalogue, and the names to their HD numbers.

The apps show the attribution of `stars.json`: "Stars: Yale Bright Star Catalogue, 5th ed.
(Hoffleit & Warren 1991, NASA ADC). Distances: Hipparcos, the new reduction (van Leeuwen 2007).
Credit: ESA, CC BY-NC 3.0 IGO. Constellations and star names: d3-celestial (c) 2015 Olaf Frohn,
BSD-3."

## The license of d3-celestial

```
Copyright (c) 2015, Olaf Frohn
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted
provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of
   conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of
   conditions and the following disclaimer in the documentation and/or other materials provided
   with the distribution.

3. Neither the name of the copyright holder nor the names of its contributors may be used to
   endorse or promote products derived from this software without specific prior written
   permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND
FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR
CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER
IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT
OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
