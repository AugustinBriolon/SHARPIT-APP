# Nutrition and food log

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Nutrition.** The food log is the athlete's own data and open to everyone; only the coach's
reading is SharpIt Pro (the server sends `{ state: 'pro_required' }` below it and never generates
it), and `NutritionView` shows a `SharpitProTeaser` in its place. `NutritionTodayStore` maps the
answer to the card's states (empty, loaded, failed — an empty day invites to log a meal, a failed read says so and opens
the day, which can retry). The Résumé card follows the gauge cells: tinted badge, energy against
the goal, the macros as columns, a context capsule. Goals, percentages and the reading are the
web's; `NutritionReadout` formats them and derives only the energy split (Atwater). The goal bar fills lime and turns caution
only past 110 % of the goal.

**Food log.** The log lives in SHARPIT (SHARPIT ADR-061, `/api/v1/food-log`, `FoodLogClient`): the
page is never a « connect a provider » wall (`connected` is always true). `FoodLogStore`, owned by
`NutritionView`, holds the day's entries by meal (Petit-déjeuner, Déjeuner, Dîner, Collations), the
targets and the recent foods. Every
write shows at once and goes out through `SharpitRetry`, put back and toasted if it fails for good;
the server rebuilds the day, so the page reads `/api/v1/nutrition` again for the totals. A described meal (`FoodDescribePage`) validated whole shows all its foods at once and goes out in one request (`FoodLogStore.add(_ drafts:)`, `POST /api/v1/food-log/entries/batch`, all stored or none), its rows swapped for the server's in one change. Open Food
Facts is asked by the server only, and « Données Open Food Facts (ODbL) » stands wherever its
products are listed or picked. The iPhone app never links or syncs MyFitnessPal — its access is
unofficial, App Review 5.2.2 (`docs/adr/0010`, a test guards the routes): the athlete imports their
own MFP export instead (`MyFitnessPalImportSheet`, a ZIP or CSV picked in Fichiers, posted as
multipart to `/api/v1/food-log/import/myfitnesspal`, `MultipartFormData`). A day without a log draws its own empty plate (never the scaffold's generic empty screen),
which invites to scan or search a first food.

*A food still pushes its portion page: the
mock-up's portion stepper docked on the search is not built.

*Macros keep one hue everywhere — carbs blue, protein purple, fat
green (`NutritionReadout.Macro.tone`) — and one order. The mock-ups' recipe, saved meals, own food, food quality, targets and import pages take the shared
list's shape; their own heroes are not built yet.

*A saved meal is a line — its name, its first foods and their count,
its energy.

*The mock-up's per-macro steppers are not built: the fields accept an empty value, which removes a
target.

**Energy ring (2026-11-15).** The ring holds what was eaten; beside it the goal, exercise, and
« Restant » (« Au-delà » once passed) — the athlete's call, reversing the mock-up's remaining-in-ring.

*« Objectif tenu » is a status pill on its own line under the
figures: laid over the plate it covered the ring.

**A described meal reads as one (2026-11-16).** `FoodDescribePage`'s review opens on the meal — the
athlete's words, the energy big, the macros' split (`DescribedMealTotal`) — over « N aliments », folded
while every food is a known one and open with « À vérifier » when one is the model's guess. A food is a
line (« 200 g · 620 kcal »); a tap opens its grams. The log still stores each food
(`entries/batch`): scores, coach flags and « Déjà mangés » are per food.

**A meal logged whole (SHARPIT ADR-134, 2026-11-16).** A described meal is logged under a name — the
review's « Nom du repas », opened on the athlete's words (`DescribedMealTotal.name`) — sent with the
batch (`group: { label }`). A swipe on the line deletes the meal
and its foods after asking (`FoodLogStore.deleteGroup`, `DELETE /food-log/groups/[id]`). A group down
to one food is shown as that food. A server older than ADR-134 ignores the name: the foods log ungrouped.

*A long press on a named meal's line offers
« Enregistrer dans Mes repas » — `saveMeal(_:name:groupId:)` sends `groupId`, so only that meal's foods
are kept, under its name by default — and « Supprimer ». A meal's page ends on « Ajouter un aliment »
alone, full width, no dock; « Copier la veille » is in « … ». In the add sheet « Autre… » is pinned at
the trailing edge, opaque; the chips' row is clipped inside it, so a chip slides under it and never
shows beyond. Seen on the simulator: the glyphs,
the long press and its naming alert, the button, a chip under « Autre… ». The context menu's preview
cuts the line's text flush at its leading edge. « Supprimer » carries its bin in red itself
(`withTintColor`, always original): on the athlete's iPhone the menu drew it in the app's ink tint.

*The whole line opens the custom-food form with that name
(`.custom(name: query)`), found or not — Open Food Facts lists a brand's other products for one it
lacks (SHARPIT ADR-136). Not shown under « Récents ». Written without Xcode: not built or seen yet.

*`FoodEatenTime` decides what goes out: logging the meal of the hour today opens
on now and sends it; any other meal or day opens on the meal's usual hour (08:00, 12:30, 16:00, 19:30,
the server's) and sends nothing until the athlete sets it — the athlete often logs the day in the
evening, and a guess never reaches the server as a fact. An untouched time follows a change of meal. A meal's page shows the time before the grams (« 12:40 · 150 g »). The server places each meal of
« Fil de la journée » at its foods' time and gives the times to the coach's reading of the day. Written
without Xcode: not built or seen yet.

**No dock under an action (the athlete's call, 2026-11-17).** Every Nutrition page ends on its button
alone, across the width (`SharpitBareActions`): the portion's « Ajouter au dîner », quick add,
describe, a recipe, an own food, a meal's page. The glass bar (`SharpitActionDock`) stays for
onboarding and the paywall. Seen on the simulator: the portion page.

**A described meal is read dish by dish (SHARPIT ADR-141, the athlete's request, 2026-11-23).** This
replaces « reads as one » and the single « Nom du repas » above. The server answers `dishes`
(`V1DescribedDish`; the flat `items` of an older server read as one dish named by the athlete's
words). The review opens on the meal's total and « N plats », then one section a dish
(`DescribedDish`): its name, editable, « À vérifier » when a food is an estimate, its energy, its
foods always shown, grams set on a tap; a swipe removes a food or the dish, and a dish left without a
food goes. A request that
never arrived is sent once more; a server failure is not, each try being a paid estimate.

**No quick add, no new recipe (the athlete's call, 2026-11-23).** « Autre… » offers « Décrire un
repas » and « Créer un aliment » only, and an unknown barcode offers to create the food. The menu was not seen on
screen (it needs a signed-in session).

*`FoodLogStore` keeps each day (`ResponseCacheKey.foodLogDay`),
paints it in `init` and on a change of day, and writes it again after the server's answer and after
every write — a page left and opened again shows the day on its first frame.

**Régularité like the other sections (the athlete's remark, 2026-11-29).** « Régularité » is a section
title as « Repas » is, with « 10 jours notés sur 14 » on its trailing side; under it, between
hairlines as the macros, the days on target, under and over, each led by its colour's dot — the
strip's legend (`NutritionRegularityReadout`); then the fourteen columns, ink on target, grey under,
caution over. No bordered panel, no eyebrow.

**The add sheet keeps its bar (2026-12-03).** The search page used to hide the navigation bar and
draw its own header; every page pushed from the sheet then brought the bar back and settled twelve
points lower a third of a second after arriving (filmed on the simulator — the athlete saw it on a
food's page). The bar now stays on the root: the meal's menu is its leading item, bare
(`sharedBackgroundVisibility(.hidden)`), the close button its trailing one. Never hide the bar on
this stack's root again.

**Scanner (2026-12-03).** The camera sits under an aiming frame (`BarcodeScannerView.aimRect`), the
rest of the picture dimmed, and only a code inside the frame is read (`regionOfInterest`). The bar
holds the lamp (`setTorch`, on the camera the scanner already holds) and a keyboard that takes the
digits by hand (`FoodBarcode.normalized`). The scan button is offered whenever the iPhone can scan
(`isSupported`): with the camera refused the page says so, opens Réglages and still takes a typed
code. A product found is felt (`.success`). An unknown code still asks through an alert. The
simulator has no scanner: checked on an iPhone only.

**The add sheet, one list (the athlete's mock-up, validated 2026-12-03).** This replaces the chips
row and « Autre… » described above. Under the search and the scanner: two bordered tiles, « Décrire
un repas » (the coach's hue; a « Pro » pill below Pro, before the tap) and « Créer un aliment » (the
nutrition hue); then one selector (`SharpitSegmentedControl`) — Récents · Mes repas · Mes aliments
(`FoodSearchPage.Shelf`). The list under it changes in place: no page is pushed for « Mes repas » or
« Mes aliments » any more (their routes are gone). « Tous » is gone: a search reads every source, and
the selector hides while one is typed. A shelf's store is read when it is first shown.

*The estimate is unchanged (server, Pro). Not runnable in the simulator.

**Offline (`docs/adr/0075`).** `FoodShelf` keeps the recent foods of every day read, the own foods and the saved
meals. A search that cannot reach the server looks through them and says so (`FoodSearchStore.isOffline`); a
saved meal or the day before is logged food by food, which the outbox keeps (`FoodLogStore.drafts(of:)`).

**A meal photographed is sent to be read (`docs/adr/0079`, 2026-12-19).** This supersedes « the image never reaches
SharpIt » for the add sheet (Visual Intelligence above still sends words only). A camera circle beside the scanner's
(« Photographier mon repas », `FoodSearchPage.photographMeal`, its choice a dialog on the button itself) offers the
camera or the library behind the one-time notice (`photoPicking`, `PhotoSendingPreference`); below Pro it opens the describe teaser and no camera
(`MealPhotoEntry`). The wait is the review itself,
redacted over placeholder dishes with the photo beside the total — never a spinner; a photo result rounds each weight
to 5 g and reads « ≈ 150 g » until the athlete sets it (`DescribedFoodLine.photoGrams`, `isPhotoEstimate`), under
« Estimé d'après la photo — corrige les quantités si besoin ». A failure keeps the photo with the server's sentence,
« Réessayer » and « Décrire en mots »; a refusal the same photo would meet again (422, 429 —
`FoodDescribeRefusal`) has « Décrire en mots » as its one button, never « Réessayer »; « Ajouter une précision » on the review returns to the words with the photo
kept. Seen on the simulator: the wait,
the review, the refusal, the entry; the camera, the picker and the « Pro » pill on the entry were not.

**Three meal photos a week are free (`docs/adr/0080`, 2026-12-20).** This replaces « below Pro it opens the describe
teaser and no camera » above: `MealPhotoEntry` and the camera's « Pro » pill are gone. The source dialog's message
and a line under the review's captions say what is left (`MealPhotoAllowanceReadout.remainingLine`: always below Pro,
with Pro from three left). Words stay Pro (`showsProTeaser`; a
`403 pro_required` is the teaser). On a photo review: every food's second line names its source
(`DescribedFoodSource`, for everyone) under « Chaque chiffre a sa source.

**After review (2026-12-20).** A Free photo goes without words, whatever seed the page opened on (`FoodDescribeFlow.sentWords`).
Below Pro a failed photo never offers « Décrire en mots »: « Réessayer », or « Reprendre une photo » (back to the search) on a
refusal, under « Cette photo ne compte pas dans tes photos de la semaine. » « Préciser » keeps the read until the new one
arrives (a failed re-read returns to it, with the reason) and is not offered once the allowance is spent. Dictation stops when
a read is sent and when the photo is removed. A tier change re-reads the allowance (`MealPhotoAllowance.reload`) and pops the
cap teaser. A food's caption keeps the `match` words first (« Open Food Facts », « Donnée de l’enseigne · pays »), `source`
where `match` is silent; one left reads « 1 photo restante cette semaine ».
