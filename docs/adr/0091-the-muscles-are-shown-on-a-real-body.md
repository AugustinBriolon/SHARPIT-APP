# 91. The muscles are shown on a real body

Date: 2026-12-24

## Status

Accepted. Amends [ADR 0085](0085-the-steel-design-is-built-beside-the-old-one.md) (no body of our own).

## Context

The athlete refused every body drawn or built by us, then the flat front and back figure, and asked for a realistic one to turn with a finger, in a man's and a woman's version, each muscle coloured by its freshness.

## Decision

- The shape is the skin of BodyParts3D 4.0, a body published by the Database Center for Life Science under CC Attribution 4.0. The licence allows a commercial use with the credit, written at the foot of the muscles page with the mention that it was changed.
- `scripts/steel-human.py` turns it into two files of 1.3 MB: a plain mannequin, its points numbered by the catalog's sixteen muscles. The muscles are outlined by us on the front and the back: the archive that holds each muscle as its own mesh (136 MB) was not needed.
- The only body published is a man's. The woman's is drawn out of it (shoulders, waist, hips, chest, limbs), so both share the same points and the same muscles.
- `SteelHuman` draws it with Metal on a layer of ours, only when it turns or changes. RealityKit has no colour by point without a shader file, which ADR 0085 rules out.
- The body follows the profile's sex. An athlete who said neither chooses it from the « … » of Santé.

## Consequences

- 2.6 MB more in the app.
- A finger finds its muscle by going through the 55,000 points once a touch.
- The sore places still use the blocky figure; moving them here takes a place for each of the server's names.
