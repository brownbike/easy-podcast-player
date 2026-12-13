# The Catalog lives on the device, edited by a PIN-gated Parent section

The **Catalog** is stored on the device and seeded from the bundled `assets/catalog.json` on first launch. A **Parent** edits it in-app behind a PIN, and can export it as `catalog.json` to refresh the seed for new builds. We rejected a hosted catalog file because it needs a backend and a decision about who can edit it, and whoever edits it controls what the listener can reach.

## Consequences

- Shows added in later builds don't reach existing installs, because the seed is copied once.
- Clearing the app's data resets the PIN, the **Catalog** and all downloads. This is a known loophole, and we accept it: the PIN stops casual changes, not a determined listener.
