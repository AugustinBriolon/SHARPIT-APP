# 0082 — A meal photo in the coach lands as a meal card

**Status:** Accepted · 2026-12-20 · the athlete's recording of the same day
**Related:** SHARPIT-WEBAPP ADR-219 (the server reads the meal first), 0079 (a photo asks first), 0080 (the Pro photo read), 0081 (the « + » card)

## Context

The athlete photographed a pan of lentils, asked « Décris moi mon repas », and got a paragraph,
a « Scores du jour » card, a « Modifier une séance · Échec » card, and a question about cancelling
a run. Then he typed « Et ça ? » over a second photo and the thread showed « Ajoute 200g de lentilles
à mon déjeuner »: a suggestion under the last answer had replaced his words and gone with his photo.

## Decision

1. **The meal is a card.** The server opens a meal photo turn with a `data-meal` part, the food
   log's describe answer. `CoachMeal` reads it and `CoachMealCard` draws it first in the answer: the
   dishes' name, « À vérifier » when a food is unsure, the energy big over the macros
   (`FoodPortionPreview`), each food a line — its name, its source, « ≈ 205 g · 238 kcal », weights
   rounded to 5 g as the food log's photo review does — then « Ajouter au journal ».
2. **Logging goes through the review.** « Ajouter au journal » opens `FoodDescribePage` already read
   (`initialRead`), on the meal of the hour: the grams, the dishes' names, an unsure food's
   alternatives can be set before « Ajouter au déjeuner », which logs through `FoodLogStore.add` (one
   batch a dish). The card then says « Ajouté : Déjeuner ». The review is opened as Pro: only a Pro
   athlete reaches the coach.
3. **A suggestion never replaces what is being written.** The follow-ups and the questions' answers
   are offered only while the composer is empty — no words, no photo, no subject, no dictation
   (`CoachStore.acceptsSuggestion`). They step aside while the athlete writes, as ChatGPT's do.
4. **No card for a call nobody was asked about.** A calendar tool part that failed before an
   approval was asked (`output-error`, no `approval`) draws no proposal card, in new turns and in
   threads already saved.
5. **The wait says what it is.** Before the first chunk of an answer to a photo, the line reads
   « Lecture de ta photo » (`CoachActivity.readingPhoto`).

## Consequences

- `-SharpitCoachDemo -SharpitCoachMeal` plays the turn: the photo, the wait, the card, two
  sentences, then « Et ça ? » and a photo waiting in the box with no suggestion offered.
- Which cards were logged is kept for the screen's life only: reopened from the history, a card
  offers « Ajouter au journal » again.
- Not seen on the iPhone, nor against the deployed server: the camera, the real read, a logged meal.
