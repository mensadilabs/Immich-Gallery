# Photo Wall Slideshow Requirements

## Behavior

- Display a **5-column × 3-row wall** with up to **15 photos**.
- Load cached Immich **thumbnails** for the wall and target 15 wall images plus one replacement during initial preload. If fewer are available, show the available photos. Load a **preview** for the featured image, using its thumbnail only while the preview is still loading or unavailable.
- Arrange the initial wall photos in a shuffled order.
- At each slide interval, randomly choose a photo from the currently visible wall, excluding the photo already featured.
- Feature the chosen photo with a randomly chosen entrance (expand from tile, slide from an edge, fade, or zoom) and show its date/location details.
- Once a photo is featured, remove it from the wall permanently. After its entrance finishes, hide its former tile and replace it in the background with the next queued thumbnail (or leave the tile empty if no replacement is available). Reveal the replacement only when the featured photo fades away; the featured photo is discarded, never returning to the wall.
- After the featured photo disappears, shuffle the remaining wall photos into new slots, preserving each photo's metadata. Repeat the selection and replacement cycle using the updated wall. Refill the queue as needed.

## Visual requirements

- Keep the wall stable while a photo is featured. The selected tile's replacement must not be visible during its featured entrance or while the featured photo is on screen. After the featured photo disappears, animate the remaining photos to shuffled positions (not chronological order).
- Do not apply the slow floating/drifting animation to the wall.
- Preserve the existing Photo Wall framing, irregular placement, expand-from-tile transition as one random option, and slide interval behavior.

## Acceptance criteria

- With at least 15 available images, the wall displays 15 photos after initial loading.
- The next featured photo is chosen from the visible wall, not simply from the front of the slideshow queue.
- The selected tile is replenished out of sight with a queued thumbnail after the selected photo has entered its featured view; the featured image never reappears in the wall when its display ends.
- Successive slides continue from the same wall contents, reshuffled only after each featured photo has disappeared.
