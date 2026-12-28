# Life on the lake

Pixel Weather should feel like a glimpse of a place that carries on between visits. In a few seconds someone checking the forecast might notice the cat following the fisher, a duckling catching up or a heron turning towards a splash. The weather, the light and the stillness of the lake remain the reason to look.

This document records the design decisions for the proposed world. [Characters](CHARACTERS.md) defines the allowed actions and encounters. [Implementation](IMPLEMENTATION.md) separates existing behavior from planned changes, including the Debug city, performance checks and rollout. The project already renders some of these inhabitants. The full set of rules below is a design target.

[Time](#time-and-continuity) · [Pacing](#the-pace-of-a-visit) · [Geography](#geography) · [Boat](#a-movable-boat) · [Weather](#weather-as-a-shared-cause)

## The experience

- The viewer observes. Taps, drags and playback retain their forecast meanings. There is no feeding, startling, petting or steering by touch. No quests, collectibles, achievements, notifications or explanations of rare sightings.
- Let people recognize individuals by silhouette, habits and relationships. The fisher stays anonymous. The same black cat waits at the same jetty, even when the fisher comes home empty-handed.
- Keep the world safe and warm. The cat always misses the sparrow. A fox can alarm a duck family and everyone gets away. Fish catches are brief and understated. No death of recurring characters, abandoned ducklings, lasting injuries, destruction of the cabin or permanent damage from a storm.
- Give weather a visible effect on decisions. A person packing up a rod, sheltering birds or an empty lake can suggest a change before the viewer reads the numbers. Characters can misjudge the weather. The forecast itself always comes from the weather data.
- Prefer small, legible actions that involve existing scenery. A head turn followed by a pause can be the whole encounter. Leave the mountain, the sky, the central light path and forecast information readable.

## Time and continuity

There are two clocks. They answer different questions.

| Clock | Governs | Example |
|---|---|---|
| Forecast time at the selected place | Local routine, daylight, season, weather, water or ice, likely whereabouts of the inhabitants, location and occupancy of the boat | At 09:00 the fisher is already on the lake |
| Time spent watching the active scene | Poses, pauses, glances, tail flicks, feeding, jumps, short trips, chance encounters and their immediate consequences | A fish jumps to port and the fisher looks up |

For the same place, instant and forecast, the broad situation should make sense across the app and widget. A change in the forecast can change the situation. The same instant can yield fresh details on every visit. Never start the same little play from its first scene on every open.

| Transition | Expected result |
|---|---|
| Open at 08:15 after leaving at 08:00 | Sample the current activity directly. If fishing still fits, the fisher may already be seated. No replay of the walk or the missing fifteen minutes |
| Open after hours or days away | Do the same amount of work as for a short absence. Do no simulation while closed and request no background updates for characters |
| Stay on a selected hour | The broad situation can hold while short actions and interactions continue. A normal glance should not advance the forecast |
| Scrub from morning to evening and back | Show an appropriate evening scene, then a plausible morning scene. Fishing can resume with different gestures, ripples and visitors. Do not rewind a jump, repeat a script or carry a pending reaction into the wrong hour |
| Play the forecast or jump to a sky event | Show coherent poses along the timeline. Skip missed events. Settle into fresh activity when the view settles |
| Refresh, switch cities or change the lake state | Reuse a compatible pose where practical. Invalidate incompatible journeys, reactions and effects together. No fish leaping through ice or person stranded on water |
| Pause observation or enable Reduce Motion | Stop the live activity clock. A still scene should read as a complete moment without movement |

**Continuity is conditional on responsiveness.** Restoring the illusion must cost no perceptible launch or resume delay. If direct sampling proves too expensive, open on a simple weather-appropriate pose and allow a fresh session. Responsiveness wins over continuity. Never simulate elapsed time to catch up.

### Place and memory

The same cast inhabits each location. Let place identity, local date, time, season and conditions vary the schedule and rare visitors. Two cities with the same temperature need not share a routine. Read daylight and local time from that city, including polar days, polar nights and clock changes. Use the same rules offline with the forecast that is available.

Keep only small, short-lived facts for the active view. A sparrow can avoid a cat that just pounced. A patch of water can quiet down after an oar stroke. A visitor can be due back from the left. Day-scale context such as a morning outing having ended can follow from the schedule. A recent catch or a fed cat can affect the current encounter. Allow such details to disappear on a jump, city change or restart.

There is **no durable world history**. Do not store friendship scores, hunger, animal populations, catches, snow tracks, individual city simulations or days of past weather. Repeated familiarity is a character trait or a short cooldown. A new day needs no cleanup job. Existing saved forecasts, locations, preferences and Debug settings keep their own lifetimes.

## The pace of a visit

Aim for something interesting in the first few seconds of active observation. It can already be in progress. Vary the interval between starts around ten seconds. A long boat trip or fishing session leaves room for birds, a stretch or a splash. Allow one main action and up to two small events, with one role per actor. At night, a shadow behind the glass or the cat on a dimly lit sill can carry the scene even when the lake is frozen.

| Level | Examples | Direction |
|---|---|---|
| Background | Wind, chimney smoke, lake motion, a mallard family swimming, room light, a sleeping cat breathing | Can continue under another action |
| Small gesture | A twitching ear, a head turn, a bobber dip, a ripple | Often enough for a short visit, especially in quiet weather |
| Main action | A landing, cast, pounce or brief chain of reactions | Normally one focus at a time. A response to the same event belongs to it |
| Rare visit | Fox, stag, owl, osprey, a surprising combination of ordinary actions | Low chance when eligible. No calendar quota or required wait |

A person and a cat can share the frame while insects move at the edges. Do not routinely schedule unrelated spectacles together. Incidental overlap is fine. If lightning or a weather transition takes attention, defer or drop the next optional action. Never pile up overdue events. During a storm or a still night an indoor gesture, a distant light or a weather effect may be the best choice. Keep occasional stretches of calm.

## Geography

The viewer looks across the water from an uncultivated bank. The cabin, the existing jetty and the fisher's everyday life are **on the opposite shore**. The boat lies between the two shores. Do not add a second jetty in the foreground.

```text
                      sky, mountain and distant flights

 left edge       forest and far shore                           woods       right edge
     <---- shore path ---- existing jetty ---- path ---- cabin door ---- woodpile ---->
                                |                         windows, eaves, ridge
                            boarding
                                |
                 fishing water ---- rowing route     far shallows
                         light and reflections
           near shallows                                     near shallows
    reeds, small rock and wild grass                reeds, shadows and fireflies

                                  viewer
```

This diagram shows connections. The terrain is the authority for placement. The path, woodpile and rock are possible small additions. Preserve the existing composition and add props only when a behavior needs one.

### Landmarks and scale

Coordinates below are zero-based source pixels, with the origin at top left. The reference landscape is 276 × 216. The shore begins at row 142. In taller layouts the cabin, roof and pier move together with the shore. Anchor near vegetation to the bottom and water positions to depth. The material map lives in [Terrain.bin](PixelWeather/Terrain.bin) and the layout in [Landscape.swift](PixelWeather/Engine/Landscape.swift).

| Place | Reference or relationship | Uses and restrictions |
|---|---|---|
| Cabin | Artwork starts at (178, 112). Door spans x 207–210, y 131–137. Main windows start at x 185, 200 and 213 | Person inside, outside or in transit through the door. Glass masks the silhouette. The cat rests on the porch above row 138 at x 185 or 193 and prefers x 189 in the evening light. The right window has two lower panes at x 213–214 and 216–217. Opening the door can cast warm light |
| Roof and chimney | Ridge near y 116, sparrow around x 190–194 just above it | Perches, cat sunning, shelter under eaves, owl at night. Keep occupants clear of the plume and one another |
| Path | Across the facade near rows 138–141, linking door to jetty and forest | Walk, meet, carry, scatter crumbs, shovel snow. A thin value change can separate feet from the foundation |
| Existing jetty | Boards x 148–179 at y 142–143. Piles at x 149, 156, 163, 170 and 177 below the deck | A shared fishing spot, lookout, perch and boarding point. Feet meet the top edge. Keep water effects off the boards. Check winter visibility |
| Open lake | The 26-column hull travels between the berth near x 151, y 146 and open water near x 102, y 158 | Boat, fish, ducks, flight, broken reflections and wakes. Keep room for motion on short and tall grids |
| Far trees and frame edges | Authored exits into cover or beyond the visible bounds | Flocks, visitors, gathering wood and arrivals. The same edge can be used again after a delay |
| Near shallows and banks | Reeds at the lower left and right, open light path between | Frog, insects, fireflies, birds and visiting waterfowl. No domestic path, cabin, second main character or permanent structure here |
| Frozen lake | Replaces the open water when the scene is frozen | Tracks, windblown snow, a fox crossing and an optional fishing hole. No floating hull, swimming ducks, ordinary splashes or open-water fishing |

Use a few hand-drawn sizes and fixed routes. The grey heron stands 19 pixels tall beside the left reeds at x 56, 39 rows from the bottom. It lowers to 16 pixels to hunt. A fish can land at x 75 on the same waterline. The bird folds its neck in flight and is only six pixels tall on the distant jetty. Ducks and ducklings can grow in steps on approach. Hide transitions in turns, wing beats or occlusion. Preserve square pixels, contact with the ground, direction of travel and recognizable features. The fisher fits a seven-pixel door. The fisher and cat share a half-pixel grid. The cat’s white chest occupies **one cell on that grid**. See [visual identities](CHARACTERS.md#visual-identities) for the pose references.

### Shared objects

Objects can connect characters who never appear together. The fisher can leave a bucket and go inside before the cat finds it. Keep only the states that affect a visible choice or trace. Props below are options for the scenarios that use them.

| Object | Visible states | Who can respond |
|---|---|---|
| Door, rooms, hearth and flue | Door open or closed, lit or dark glass, changing fire and smoke | Fisher, cat, sparrow, moths and visitors in the clearing |
| Jetty, bench or sunny board | Wet, dry, snowy, occupied or free | Fisher rests, cat warms up, heron lands, sparrow pecks |
| Tie line, oars and boat lamp | Secured, released, rowing, drifting, lamp on or off | Fisher boards, birds leave, fish scatter and ducks turn |
| Rod, float and bucket | Packed, cast, bite, line taut, bucket empty, holding a catch or tipped over | Fisher, fish, cat and curious heron |
| Hand lantern | Carried, set down or extinguished | Moths circle it, cat follows, light reaches the path or water |
| Woodpile, feeder and birdhouse | Wood available or just collected, feeder empty or seeded, perch free or occupied | Fisher tends them, sparrows arrive, cat watches |
| Branches, reeds, stone and water | Cover, disturbed stems, bathing spot, rings or wake | Perching birds, insects, frog, fish, ducks and heron |
| Snow and ice | Unbroken snow, tracks, cleared path, open fishing hole or fresh drift | Fisher, cat at the edge, fox and deer |

### Travel and occupancy

- The fisher moves between rooms, the door, shore path, work spots, jetty, boat and designated fishing positions. An optional winter branch reaches a hole in the ice. The cat stays on the cabin side and can follow along the bank, inspect the first footprints or retreat to the window.
- Birds use authored approaches and exits. A sparrow leaving one perch can land at another. A teeming foreground and a distant animal cannot interact simply because their screen coordinates overlap.
- Give each place a small set of possible occupants, approach directions, cover, landing height, light, reflection and seasonal availability. Two animals can share a bank. A single perch or boarding position can be occupied. Wait, choose another permitted spot or yield.
- When someone steps out of sight, decide once whether, when and where they can return. No offscreen walking or invisible population simulation. Recheck the return against current weather and occupancy.

### A movable boat

The boat must travel. Keep its familiar open-water position as a possible fishing or resting location. At other times it can be closer to the jetty and the center can be empty. Choose a reachable berth for boarding. Pulling an empty boat the last short distance with a line is an optional variant. No unexplained trip to an unreachable mooring.

Show the sequence when watched continuously. The fisher approaches, boards, the hull settles, the line is released, oars disturb the lake, rowing slows and the boat drifts at the fishing spot. Reverse the journey when returning, secure the boat, step ashore and walk home. In a time jump select the appropriate phase directly. The fisher cannot be at the window and in the boat together.

Move the lantern, passenger, wake, shadow, reflection and collision area with the hull. Preserve the existing response to gusts and swell. In winter omit the floating boat. A snow-covered hull pulled up beside the cabin is an optional composition study.

## Weather as a shared cause

Use the weather already available to the scene. The existing moving gust is a model for interaction. Water, hull, reeds, crowns and smoke respond to one front at different places and times.

| Condition | Likely response or short-lived trace |
|---|---|
| Sun, shade or heat | Cat seeks warmth or shade. Insects gather. A passing cloud or large bird can startle surface fish |
| Wind rising | A sparrow braces, birds adjust course, ripples strengthen, smoke bends, loose leaves drift. The fisher may pack up |
| Rain approaching | A near-term sample can discourage a trip, prompt a return, securing the boat or putting things away. An unexpected shower can still catch someone out |
| Rain easing | Drops linger on eaves, gusts shake wet branches, the jetty looks wet and a small puddle attracts a sparrow. Frogs and birds reappear |
| Lightning | Terrain and lake flash together. A delayed disturbance can startle one group. Thunder can remain a silent internal cue |
| Fog or twilight | Shorter visual range, warm lamps, a silhouette emerging from cover, moths near light |
| Cold, snowfall or thaw | Stronger hearth, firewood trips, shorter visits outside, tracks, roof snow, a small slide or temporary snowman. Fresh snow or drifting snow softens traces |
| Freeze or spring warmth | Use the lake state and available seasonal cues. A rim of ice, melt patches or a beached boat are optional art ideas, never a requirement for a multi-day weather model |

Use simple local conditions and at most a small look ahead. Do not invent past rain or snow from missing data or silently change the displayed forecast to suit a story. A trace may outlast its cause within a session. A glimpse of tracks without the fox is a valid scene.

## What should remain true

1. A short glance can reveal life, and a still image makes sense on its own.
2. A second visit can surprise the viewer without contradicting the selected place, forecast or major activity.
3. No task runs just to keep the world alive while away. No archive grows with visits or cities.
4. Every movement and reaction belongs to the [catalog](CHARACTERS.md). No character can wander to an arbitrary point.
5. Where a behavior would obscure the forecast, violate the geography or introduce a visible delay, choose the simpler scene.
