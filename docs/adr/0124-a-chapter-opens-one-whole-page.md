# 124. A chapter opens one whole page

Date: 2027-01-01

## Status

Accepted. Amends [0122](0122-each-measure-has-its-own-object.md) and [0123](0123-sante-answers-four-questions.md).

## Context

On Santé each figure of a chapter opened a page of its own: the weight, the pulse and the age their new ones, the fat, the variability, the breath and the VO₂max the common one. The athlete expected to touch a chapter anywhere and find everything it names in one page. They also asked that the blood never ask for markers to log, and that what the pages say be checked against the literature (2027-01-01).

## Decision

1. **The weight, the heart and the age open whole** (`SteelChapter.open`): one arrow, no way in on their figures. The day keeps its six ways in, having no page of its own.
2. **Each page holds every measure its chapter names.** The weight has its two fats, the heart its variability and its breath at night (`SteelStrip`, as wide as the page and low), the age the VO₂max and the blood. A VO₂max has one reading, so a rule and no curve. Only the blood has a page under this one: it can hold much.
3. **The blood follows what was logged** (`SteelBloodReading`, tested): an arc a result for which the lab gave a range, those outside it named. Nothing is said to be missing; the age of the blood shows only when a test can give it. The same ring, large, opens the page of the test (`SteelBloodRing`), where « 2 hors plage » replaces « tout va, 2 à surveiller ».
4. **A sentence goes no further than its source.**
   - A watch misreads the VO₂max by 7 % or more ([Fenix 6, 2025](https://pubmed.ncbi.nlm.nih.gov/39797066/)), several years of age at this slope: « fairly sure » is gone, the page says « give or take several years ».
   - The pulse spares two years at most by our own rule, and the page says so.
   - The variability is how much the time between beats varies, not that time ([review](https://pmc.ncbi.nlm.nih.gov/articles/PMC11204851)).
   - Nights and breathing are links seen, never causes.
   - A lab's range leaves out one healthy result in twenty ([review](https://pmc.ncbi.nlm.nih.gov/articles/PMC10932992/)): out of range is not called ill.
   - Consumer scales are 2 to 4 kg of fat off ([JMIR 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8122302/)).

## Consequences

- The fat is drawn on today's scale only and the visceral index held to its brand's range (SHARPIT ADR-262). Against a server before it, a change of scale shows as a fall.
- The year of the variability stays behind Récupération and Sommeil, on the common marker page, as the steps do from Santé.
- An athlete without Pro still reads their breath and their blood on the page of the age.
- Not checked at its source: how PhenoAge turns its score into years, and the effect of a late bedtime on the pulse.
