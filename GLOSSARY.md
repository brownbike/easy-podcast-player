# Easy Podcast Player

A single-user Android podcast app for a teenager. The listener can only reach podcasts that a parent has approved.

## Language

**Podcast**:
A show the app can subscribe to, identified by an RSS feed. Has a title, a feed, and artwork.
_Avoid_: Show

**Catalog**:
The set of **Podcasts** the listener is allowed to see and play. Nothing outside the **Catalog** is reachable.
_Avoid_: Whitelist, show list

**Parent**:
The person who knows the PIN and may change the **Catalog**. Acts on the listener's own device.
_Avoid_: Admin, owner

**Seed**:
The **Catalog** shipped inside the app and copied onto the device on first launch. After that the device's own **Catalog** is the source of truth.
_Avoid_: Default catalog, bundled list

**Export**:
Writing the current **Catalog** out as a `catalog.json` file so it can become the next **Seed**.

**Import**:
Replacing the whole **Catalog** with the contents of a `catalog.json` file. Never a merge.
