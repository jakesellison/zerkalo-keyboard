# Licensing and attribution

Zerkalo’s original source code, scripts, tests and documentation are licensed under the [GNU General Public License, version 3 only](LICENSE) (SPDX `GPL-3.0-only`). The license covers the original code in the macOS app, input method, JavaScript decoder and website. This project comes without warranty as described in the license.

## English vocabulary

The packaged `words.txt` is a filtered and reordered list derived from Robyn Speer’s [wordfreq 3.1.1](https://pypi.org/project/wordfreq/3.1.1/). The data remains under [Creative Commons Attribution-ShareAlike 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Keep the accompanying `Credits.txt` with the data. The wordfreq Python library is not bundled.

The freely available SUBTLEX data is credited to Marc Brysbaert and colleagues. The SUBTLEX references from wordfreq include Brysbaert and New (2009, US), Brysbaert et al. (2011, German), Cai and Brysbaert (2010, Chinese), Keuleers, Brysbaert and New (2010, Dutch), and van Heuven, Mandera, Keuleers and Brysbaert (2014, UK). See the upstream package for full citations.

## Context model

Red Ducks Studio trained the [context table](engine/context.json) on normalized English sentences from [Tatoeba contributors](https://tatoeba.org/en/downloads) under [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/), [Ubuntu IRC logs](https://huggingface.co/datasets/common-pile/ubuntu_irc) and [Project Gutenberg books](https://huggingface.co/datasets/common-pile/project_gutenberg) from The Common Pile v0.1. See the [credits](engine/Credits.txt) and [training notes](tools/context/README.md) for sources, modifications and reproduction steps.

## Other materials

The website uses the [GitHub mark from Primer Octicons](https://github.com/primer/octicons/blob/main/icons/mark-github-16.svg) under the [MIT license](site/Octicons-LICENSE.txt).

Apple frameworks and language models are supplied by macOS. Zerkalo does not redistribute them. The Zerkalo and Red Ducks names and logos identify the original project. Please use distinct branding for independently distributed forks.
