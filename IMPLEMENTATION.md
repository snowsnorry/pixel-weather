# Implementing life on the lake

[World decisions](WORLD.md) · [Character and interaction catalog](CHARACTERS.md) · [Scheduling](#scheduling-actions-and-reactions) · [Moving the boat](#moving-the-boat) · [Debug city](#debug-city) · [Delivery order](#delivery-order) · [Verification](#verification)

This is a plan for incremental changes to the existing renderer. The product decisions are in the two companion documents. Names of new types, timing ranges, limits and stage boundaries below are proposals. Measure them before treating them as permanent. The goal is a few convincing, connected actions at low cost.

## Current implementation

[LakeLife.swift](PixelWeather/Engine/LakeLife.swift) schedules 34 scenarios across the eleven stages. All [twenty encounter chains](CHARACTERS.md#twenty-possible-chains) have a playable route. A visit can contain many encounters, with one main action and up to two supporting events at a time. Individual steps can be skipped according to the conditions and seed. The wider behavior catalog also contains optional ideas beyond these chains.

- `LakeTime` carries the interpolated instant and local offset. `LakePlan` samples the cat's resting place and the heron's presence in three-hour windows. Place coordinates and the local day provide stable variation. A widget or still view samples this plan directly.
- `LakeSession` belongs to the current dashboard across layout changes. When conditions permit, it starts an opening action after 1.6–3 seconds. Each automatic start schedules the next decision 7–13 seconds later. If nothing fits, retry after three seconds. A recent splash quiets its own patch for 15 seconds. Meteors wait at least 45 seconds after the last trail fades. Rare visitors share a 65-second break after departure. Seeking discards the visit. There is no background job or saved session.
- `LakePose` resolves a small set of possible responses from the encounter seed and elapsed time. [ShoreActors.swift](PixelWeather/Engine/ShoreActors.swift) draws the far-bank meeting, missed pounce and dragonfly. [Heron.swift](PixelWeather/Engine/Heron.swift) anchors the bird, the local fish landing and the frog’s escape to the same foreground waterline. Only a separate far-bank rise can prompt the fisher to move. The cabin suppresses its window silhouette while the fisher is outside.
- [HeronTrip.swift](PixelWeather/Engine/HeronTrip.swift) gives the heron ten seconds each way. The projected distance across the water sets the apparent size, horizontal position and waterline on every layout. The shoulders anchor the neck, wings and trailing legs. Each crossing takes twelve continuous wingbeats, quicker just after takeoff and steady over open water. The cat waits for the bird to land before approaching. An axe blow can send the heron along the near bank instead. It turns in the reeds, clears the left edge about two seconds after liftoff and flies back at a slower pace once the fisher is home. Both routes use the same poses and wing motion.
- [Cat.swift](PixelWeather/Engine/Cat.swift) draws the cat on a 552-column grid after the other shore actors and before precipitation. Routes use landscape coordinates until drawing. The cat hops between the porch and jetty, with cool highlights in shadow. Sill poses preserve the mullion during a turn, a tail flick and a duck. Only the 276-column widget transition frames need coverage sampling for the smaller cells.
- [Encounters.swift](PixelWeather/Engine/Encounters.swift) shares one cat location between the sill, indoors and the path. Dawn, dusk, warm nights and a clearing shower each have their own route. The previous hourly sample can supply evidence of rain during the next half hour. A live transition can also leave six seconds of wet eaves. Debug supplies this cue when rehearsing **After rain**.
- [FisherSprite.swift](PixelWeather/Engine/FisherSprite.swift) draws the fisher on the same 552-column grid. The shore, boat and ice routines anchor each pose by its center and bottom row in landscape coordinates. The [fishing gear and hand tools](PixelWeather/Engine/FisherGear.swift), catches, oar, mooring line, feeder and firewood share that grid. Moving endpoints are rounded after conversion to the finer grid. The boat hull, ice hole, light halos and water rings use landscape pixels. The window shadow uses the cached room lighting and leaves both window bars clear. For a 276-column widget transition, average the occupied cells of each fisher pixel and apply their combined coverage once.
- [Fisher.swift](PixelWeather/Engine/Fisher.swift) shares the walk, threshold, rod and float between chores and fishing. [BoatTrip.swift](PixelWeather/Engine/BoatTrip.swift) samples two half-hour windows beginning between 07:00 and 08:00 and between 16:00 and 17:00 local time. The first and last eighths of each window map to the outbound and return journeys. The middle maps to fishing, keeping the hull in the same position in a widget and a live scene even when their catch timings differ. The scheduler can also start a trip during an eligible visit.
- The next forecast sample can suppress departure or prompt an early turn. Mirroring the trip age preserves the hull's position on the way home. If the line is already out, the fisher reels in first. The hurried return displaces a pair of ducks and skips the food offer. Ice cancels the trip. The same cached hull anchors the rower, oar, reflection, wake and rain exclusions. The original, unoccupied hull remains available to the isolated landscape reference tests.
- [WaterEdge.swift](PixelWeather/Engine/WaterEdge.swift) draws the near mallards and the frog. Pairs and families swim at four source pixels per second. A crossing takes 81 seconds, or 87 if a duckling falls behind and the family waits for six seconds. Only a straggler can trigger the confrontation with the cat. In Automatic, the swim shares observation time with the rest of the lake. Exclude another crossing, the boat trip and the osprey during the swim. When the family will warn the cat, choose a scenario that leaves the cat free from 30.6 to 36.8 seconds. The route passes behind the heron on short grids. Thunder and a returning boat can prompt a pair to surface and dive locally.
- [Mallards.swift](PixelWeather/Engine/Mallards.swift) draws one to three adults farther out. The flock and the near crossing share a single place in the schedule. Arrival and departure are independent choices. Each follower lands 0.18 seconds after the previous bird. A diving osprey triggers takeoff at 4 seconds on its own clock. Each mallard accelerates from its current position and the crossing ends when the last bird clears the screen. A high pass leaves the original route intact.
- [WinterLife.swift](PixelWeather/Engine/WinterLife.swift) stores one expiring trail or snow mound. New snow speeds its disappearance. Eave drips can continue for six observation seconds after rain stops.
- [Visitors.swift](PixelWeather/Engine/Visitors.swift) provides four rare visitors. After a visit the group rests for 65 seconds. [Seasons.swift](PixelWeather/Engine/Seasons.swift) uses the local calendar month with a six-month shift south of the equator. Weather and daylight still gate each activity.
- After a catch on the jetty the fisher sometimes leaves the bucket unattended. The cat can tip it or leave it upright. The fisher comes back for it in either case. In winter a feeder by the woodpile attracts one to three sparrows. A lone bird eats undisturbed. Two birds on the tray can knock a seed onto the snow.
- The live session listens for a rendered lightning flash. After a short delay the cat ducks out of sight. Up to four birds can leave the canopy. A quiet response stays indoors. A quiet interval prevents a repeated disturbance. A forced rehearsal uses the same lightning renderer with its clock tied to the action so a paused flash stays visible.
- [LakeChecks.swift](Tests/LakeChecks.swift) exercises the clocks, pacing, weather, rehearsal presets, journeys, footprints and single chest pixel. The simulator test `testLakeLife` checks the Debug menu, captures encounters and scrubs the forecast in both directions.

## Renderer integration

| Existing code | What to keep and what to change |
|---|---|
| [Forecast.swift](PixelWeather/Engine/Forecast.swift) and [Artwork.swift](PixelWeather/Engine/Artwork.swift) | `Day.frame(at:)` interpolates samples into a `Frame` with local hour, `Moment`, weather, temperature, wind and frozen state. It supplies the routine with place and forecast time via `LakeTime` |
| [PixelWeatherApp.swift](PixelWeather/PixelWeatherApp.swift) | `Dashboard` owns the cursor, playback, event jumps, Debug editor and selected day. Signal when a seek is in progress and when it settles. A display change alone should not start a new visit |
| [WeatherScene.swift](PixelWeather/WeatherScene.swift) | A view owns its `Painter`. The active timeline requests up to 30 updates per second. Terrain is cached between passes, normally refreshed after 0.08 seconds or earlier on input changes. Preserve this distinction and the existing pause, still and Reduce Motion paths |
| [SceneMotion.swift](PixelWeather/Engine/SceneMotion.swift) | Elapsed motion, wind, gusts, waves and smoke already share a clock. Keep it continuous when weather changes. Use local gust pressure for a balancing bird or moving hull |
| [SceneEvent.swift](PixelWeather/Engine/SceneEvent.swift) | The session starts fish, meteors and flocks. Their drawing routines receive the age of the action and its seed |
| [RoofBird.swift](PixelWeather/Engine/RoofBird.swift) | The sparrow can arrive and leave on either side. A gust lifts it in flight, extends its glide or makes it crouch on the ridge |
| [Cabin.swift](PixelWeather/Engine/Cabin.swift) | Room lights already follow local and solar time. The hearth reacts to cold and a silhouette can cross the left window on a 71-second cycle. The fisher's location controls that silhouette |
| [Fireflies.swift](PixelWeather/Engine/Fireflies.swift), [Lightning.swift](PixelWeather/Engine/Lightning.swift), [Rain.swift](PixelWeather/Engine/Rain.swift) | Reuse the existing weather gates, flashes, rain impacts and drips. Report selected changes once. Do not send an event for every particle, illuminated pixel or frame of a flash |
| [Landscape.swift](PixelWeather/Engine/Landscape.swift) | `SceneGrid` anchors the drawing. The water pass samples terrain and prepares hull shadows, crests and the final `BoatPose`. The route position preserves local motion and lighting |
| [CityRow.swift](PixelWeather/CityRow.swift), [WeatherWidget.swift](PixelWeather/WeatherWidget.swift) and [widget timeline](Widget/PixelWeatherWidget.swift) | Sky-only art needs no cast. A full static landscape can sample one coherent situation. No live simulation per card, widget or forecast entry |

## Minimal architecture

Start with plain Swift values in the shared engine. Keep the forecast immutable and keep drawing separate from choices. Add files to the targets and offline checks that use them. No new service, model, database, pathfinder, general physics engine or background work is required.

| Proposed responsibility | Inputs and output | Lifetime |
|---|---|---|
| `WorldContext` | Selected instant, place identity, local calendar, current frame, optional near-term weather hint and presentation mode | Construct from the day and cursor when inputs change |
| `WorldPlan` | A small direct lookup of routine, major activity, possible visitors, cabin occupancy, boat phase and location | Recompute only when the relevant place, time interval or conditions change |
| `WorldSession` | Current finite actions, phase start times, occupied spots, next choice, pending reactions, short cooldowns, recent traces and local random state | One active observed scene. Discardable |
| `WorldPose` | Small read-only snapshot of positions, poses, hull, contacts, light, masks and visible traces | Sample at the requested time. Can be drawn repeatedly without advancing the story |

Start with one paired interaction. A few enums, arrays and switches can cover these responsibilities in a single file. Share a helper only when another behavior actually needs it.

```text
Day + cursor + place  →  context  →  plan  →  resting pose
                                     │
                   active view only  ↓
          observation time  →  session decisions  →  live pose
                                                       │
                              terrain and water  ←─────┤
                              sprites and effects ←────┘
```

### Sampling a place and an instant

1. Derive the selected timestamp from the same neighboring sample times and interpolation fraction as `Day.frame(at:)`. The first sample can be partway through an hour. Neither the array index nor `start + cursor × 3600` is a general timestamp. Handle the last sample, a single offline sample and Debug's closing midnight.
2. Use the forecast's place identity and time zone. Keep solar phase distinct from civil time. Use the actual instant to disambiguate a repeated local hour. Respect local seasons, daylight and polar conditions. Avoid another astronomy calculation.
3. Pick among a short list of authored time windows, such as waking, morning chores or fishing, midday rest, afternoon errands, evening return and sleep. Vary choices and start times by a stable combination of place, local date and window. Do not use a process-randomized hash, translated city name, forecast fetch time or position in a sliding forecast array as the shared seed.
4. Apply cheap eligibility checks for wind, temperature, visibility, rain, storm, available light and `frame.frozen`. Today the lake state belongs to `Day`, with a Debug override. Use it consistently. A single nearby forecast sample can discourage a trip or bring it to an early close. Skip anticipation when unavailable. No additional downloads or weather history.
5. Find the current phase directly from its start and duration. For an outing this gives the route, seat or berth, passenger and occupied spot as a unit. Reopening in mid-trip must not replay departure. Never scan from midnight, advance by elapsed wall-clock ticks or regenerate a day of encounters.

At the live “now” position, use the actual selected current instant as it advances within the valid forecast. Avoid freezing the routine until the next network refresh or rebuilding the forecast on every drawing tick. While previewing an hour, keep that selected instant fixed.

### Observation and discontinuities

Use fresh randomness for short actions. Pick once on entry to a decision, then retain the choice. Avoid the same opening action on every visit. Do not re-roll on redraw, terrain refresh, rotation or a small change in weather blend. A fixed observation seed belongs in Debug and tests.

| Situation | Action |
|---|---|
| First live frame | Draw the current broad situation. Choose a plausible ongoing pose or a near-term gesture. Do not force all actors to enter from the screen edge |
| Ordinary visible time | Advance short actions on active elapsed time. Only reconsider decisions at a deadline, action boundary or relevant cue. Sample smooth movement between decisions |
| Continuous drag, playback, rewind or event glide | Use cheap timeline poses. Do not roll choices or dispatch the events crossed by the cursor. Keep compatible wind and water motion continuous |
| Seek settles | Reconcile the selected routine, release abandoned spots and drop stale cues. Start a fresh observation branch even on returning to a previously previewed hour |
| Normal “now” change or refreshed forecast | Preserve still-valid actions and the selected instant where possible. If a necessary transition is visible, allow a short safe exit. If the surface changes, replace conflicting actors, props and effects together |
| Modal covers scene, app inactive or scene hidden | Pause observation. Do not advance on repeated draws or accumulate debt. On return sample current conditions, discard expired details and resume a compatible pose or start fresh |
| City changes | Drop the old session, all pending returns and traces. Derive the new plan independently. No array of saved sessions |
| Resize or different widget crop | Reproject named anchors and route progress. Do not interpret the layout change as movement, a new encounter or a new seed |

Keep observation time independent of the existing weather motion reset at time zero. If several render passes request the same instant, there must be only one decision. Static samples should be pure. A delayed frame can skip a cosmetic gesture. Never run an unbounded loop to deliver missed events.

## Scheduling actions and reactions

A scenario has a participant, eligible places, entry conditions, a few poses with durations, allowed next steps, interruption rules and an exit. Refer to the [finite actions](CHARACTERS.md#allowed-scenarios) and [twenty chains](CHARACTERS.md#twenty-possible-chains). Implement short, named choices rather than a score for every possible desire. Familiarity, fear, curiosity, hunger, tiredness, warmth, mood and territory can usually be represented by one current activity, one preference or a recent outcome.

### Fishing pace

The boat, jetty and ice routes each allow zero to five bites. The weights for counts 0 through 5 are 8%, 15%, 24%, 27%, 18% and 8%. Each bite has a 65% chance to land a fish. Even a visit without a single bite lasts about 64–115 seconds at the fishing spot, excluding travel and any later bucket retrieval.

The first bite, if any, comes 15–28 seconds after casting or opening the hole. A three-bite visit has a 12–22 second gap and a 28–48 second gap in either order. On busier visits, extra bites divide the long gap into shorter waits of at least 12 seconds each. The fisher can keep waiting long after the last bite.

The visit seed fixes these times and outcomes. `age` advances through the entire session. `routeAge` holds the travel poses during the extra wait, so walking, rowing, the bucket, the returning sparrow and the cat keep their normal pace. The sky and nearby wildlife continue on their own schedules. An approaching shower can still end a boat trip early.

### Sharing the scene

One observation delta advances all occupied places. Only the main action can send the fisher outside or move the boat. A fish that causes the fisher to change spots counts as a main action. A rare visitor also takes the main place. The other events use up to two of the following three places.

| Place | Events | Conflicts |
|---|---|---|
| Sky | Flock, migration, meteor or witch | One flight at a time. An osprey brings its own birds |
| Lake crossing | Near pair, brood or mid-lake flock | Exclude boat trips. Only the mid-lake flock can share the lake with an osprey. Reserve the cat for a brood encounter |
| Small action | Stretch, roof visit, frog, local fish, dragonfly or night ripples | Check the active scene in either start order. During fishing keep jumping fish by the near reeds. Reserve the cat for the bucket or the returning boat and the sparrow for the landing |

Check simultaneous starts in both orders. For staggered starts compare the remaining actions on the same clock.

- A weather warning can turn the boat around only before the normal return. Let gestures already in progress finish. Skip the welcome if the cat cannot finish stretching and start the walk in time.
- The cat watches the fisher from the fourth second until the return from the pier or the end of the bucket scene. Include the entire fishing wait when checking a future brood encounter.
- At selection, compare the fish's arc with the path from the last duckling to the leading adult. Try one alternate encounter if they overlap. Keep the same choice for the accompanying dragonfly, heron and fisher.
- During the 15-second quiet interval at the left reeds, start the frog at the right rock. Keep it there for the whole action. The heron stays idle and the nearby fireflies can scatter.

The renderer draws the cabin, fisher, cat and heron once each. It takes the appropriate age and seed for each gesture. A named Debug rehearsal always runs alone. A storm reaction still depends on an observed flash.

At night or in sheltered weather **Passing the window** moves a shadow through the left room, sometimes pausing. **Draw the curtains** changes the window and the light spilling onto snow and ice in sheltered weather. **Tend the hearth** ties a walk to the fire and chimney plume below 16 °C. **Cat at the window** briefly lights the right panes after bedtime. **Night ripples** follows one to three surfacings along a single quiet patch on calm open water above 4 °C. Frozen nights keep the indoor choices. The night sky and rare visitors retain their separate cooldowns.

### Starting values to test

- Aim for an already interesting frame or a visible cue within roughly 2–5 seconds in a suitable live scene. Early examples include a head turn, two hops, a bobber dip or the flick of a tail. A hidden random choice does not count.
- Measure the 7–13 seconds between starts. Keep linked responses inside their action. Allow a longer quiet spell if no action fits. Do not wait several minutes for ordinary interaction.
- Usually allow one prominent action and its short responses, plus subtle background motion. A flock passing in the distance may coexist with a resting animal. Do not deliberately start a second unrelated spectacle to fill time.
- Give weather transitions priority and avoid competing with lightning or a meteor. Make rare visitors low-weight eligible choices. Do not implement timers spanning days or force a rare encounter on every cold start.

### How a cue travels

1. A phase boundary emits a cue once, for example a fish landing, an approaching hull, a door opening, a light changing or a disturbance after lightning. Include source, location or water patch, time and strength only as needed.
2. Consider the small set of listeners listed for that cue. Check the right shore, distance, cover, line of sight or audible range, weather, occupancy, current action and cooldown. A sound cue can be entirely silent to the viewer.
3. Select an allowed response or no response. Give it a short delay, then recheck its conditions. A bird should not fly away from a cat that is already indoors. Prefer an immediate safety response over curiosity.
4. Let the result change a nearby object, emit one further cue or end. Schedule future steps only as needed. Limit pending responses and repeated source–target pairs. A short chain can contain many animation poses without triggering a new round of decisions at every pose.
5. Release any occupied place on exit or cancellation. Resume a prior activity only while it is still possible. Drop expired work and return to rest.

For example, the current fish jump can yield a landing point and time. A heron in the same patch turns its head after a brief pause. It may stop there, step closer or strike. A strike leaves a ring and briefly lowers that patch's chance of another jump or bite. One expiry per patch is enough. An approaching boat can interrupt the hunt. Do not model individual submerged fish.

A few local cues can also give the world memory. Store a footprint trail, fading rings, a wet ledge or a recently vacated perch only until its expiry. Weather can erase a trace earlier. There is no need to serialize a session, write to the widget keychain, maintain a relationship graph or tick offscreen actors. An offscreen return needs just an entrance, a due time and a permitted action.

## Geography and rendering

Use the [source coordinates](WORLD.md#landmarks-and-scale). For every authored spot specify a support point, depth, permitted occupants, adjacent routes, occlusion and seasonal availability. Start with just the door, path, roof, jetty and adjacent water. Use hand-set segments and simple arcs. Interpolate progress, then round the final contact point to a source pixel. An actor can change size only at an authored depth transition.

- **Coordinate systems.** Move original land positions by `grid.extraSky`, refer to the lake through `grid.shore` and `grid.lake`, and use distance from `grid.height` for foreground reeds. Keep header clearance. The existing overlay uses 688 units across 276 columns. Convert once at the rendering boundary. Clip every pixel including offscreen wings, reflections and wakes.
- **Depth.** Place silhouettes inside the cabin behind window bars. Keep roof visitors on tiles. Pass relevant lights and contact shadows into the water or ice pass. Let a person sit behind the gunwale. Respect shore, pole and reed masks, fog, precipitation and the foreground fade. Keep distant flight clear of terrain. Do not paint a reflection on dry land or unfrozen ripples on ice.
- **Cost.** Draw small moving poses in the existing overlay where possible. Reuse the terrain cache and particle batches. A tail flick should not invalidate the mountain, sky or astronomy. When a terrain pass is needed, use the same sampled pose for both layers so passengers and reflections do not drift apart.
- **Identity.** Check the [cat patterns](CHARACTERS.md#visual-identities) both facing left and right. Only one white chest pixel, below the head. No orange coat at sunset. Adjust edge light, background or perch before increasing the animal's size.

### Moving the boat

The berth starts at column 151, four rows below the existing jetty. The open-water endpoint is at column 102, sixteen rows below the shore. Keep the following checks when extending the route.

1. Define a short segment from berth to open water and a few allowed fishing positions. Make boarding, seated travel, fishing, approach, tying and disembarking explicit. Avoid conflicting hull visitors. A resting heron leaves before boarding. Ducks can yield early.
2. Supply the route position to `BoatPose`. Add existing swell, local gust, pitch and limited drift around that position. Sample the gust at the moving hull rather than permanently at x 0.41. Allow a slight boarding dip. Keep the pose bounded at the jetty and throughout the turn.
3. Share the actual pose and hull footprint with the passenger, gunwale clipping, oars, line, lantern, reflections, crests, shadows and wake. Audit direct pixel indices in the water and lamp passes, including pixels several columns beyond the hull.
4. Use the cached hull in [Rain.swift](PixelWeather/Engine/Rain.swift) and test launch zones in [SceneEvent.swift](PixelWeather/Engine/SceneEvent.swift). Check the whole arc and both splash ellipses against the moving boat, pier, banks and reeds. The previous location must become usable again.
5. Disable water travel, floating hull and its effects on ice. Resolve an ice outing separately. Check that the winter art actually shows support under the character before reusing a summer jetty pose.

## App, stills and widgets

Share the broad plan for matching place, forecast instant and inputs. A weather refresh may legitimately alter it. The widget and app need not match a tail movement, a passing bird or the exact progress of a ripple.

- Only the active main landscape needs live encounters. Keep forecast gestures, VoiceOver behavior and the observer-only interface unchanged. Do not make sprites tappable.
- For Reduce Motion, still previews and full landscape cards, sample a legible resting pose. Avoid freezing a character halfway through an unsupported leap. Sky-only cards skip the world entirely.
- Keep the existing widget timeline and location isolation. There is no new background simulation, refresh request or persisted world payload. Show a coherent snapshot for the widget's selected hour and place even when the app is closed.
- The current tap transition renders 24 images over two seconds for eligible families. Its destination still, transition frames, overlay differences and resting pose must agree. Share the plan and pose inputs between independent painters. Suppress new chance encounters during that transition. Preserve the final motion fallback and static paths for small widgets, Reduce Motion and existing platform exceptions.

## Debug city

Search for **Debug** and open **Debug · Scene**. [DebugScene](PixelWeather/DebugScene.swift) supplies 24 hours plus closing midnight at 50° N, GMT with one set of conditions throughout. The **Life** tab in [DebugPanel](PixelWeather/DebugPanel.swift) controls the observation clock independently of the forecast.

1. Choose **Summer Day** and a scenario. Each named rehearsal starts at seed 21, chosen to show the full response. Fish, dragonfly, frog, mallard family, jetty contest and firewood rehearsals include a heron when conditions permit. When a scenario is unavailable, scroll down and tap **Set matching weather and time** to apply its rehearsal preset. Use **Rain in next hour** during a boat trip to turn back early. This toggle changes only the forecast hint for the action.
2. **Step** advances 1/30 second and **Next** jumps to the next key pose or decision. Both leave the action paused. Select 1× to resume, or 5×, 10× or 60× to scan ahead. Weather animation continues at its own speed.
3. **Replay** restarts the visit at its current seed. **New visit** or the seed stepper changes the variation. **Automatic** returns control to the scheduler. **Inspector** displays the main action and its timing or the next check, plus the names and ages of supporting events. **Guides** marks the path and anchors. Scroll to reach the lower controls on short screens.
4. Presets and reset clear these controls. The editor saves weather settings separately. Reduce Motion keeps the scene still.

For simultaneous events, select **Automatic**, enable **Inspector**, set the visit seed and tap **Replay** at 1×. Check these combinations before testing the individual rehearsals.

| Preset | Seed | What to watch |
|---|---:|---|
| Summer Day | 32 | The fisher rows out. Distant birds cross and a fish rises near the reeds |
| Summer Day | 492 | The jetty fishing trip includes a bucket. Watch the roof, sky and water while the fisher is busy |
| Summer Day | 67 | The family swims for 87 seconds. Other events continue through the encounter with the cat |
| Frozen Lake | 32 | A sparrow visits the roof during ice fishing |
| Moonlight | 4 | A meteor passes, ripples spread, the fisher tends the hearth and a shadow crosses the left window |

### Variation within a visit

The seed determines the count and timing of short movements. `Gestures` spreads them across a bounded interval without saving a timeline or scheduling callbacks. Debug resolves key poses from these same timings. The cat's tail and the heron's idle glances use observation time so starting another event leaves them in phase.

- The fisher spends 21.6–49.5 seconds at the chopping block, setting up three to six logs and splitting each in two or three blows. After setting a log upright, the fisher pauses for 0.1–0.4 seconds before lifting the axe. The first or second blow can startle the birds. After the last split, the fisher gathers the wood and carries it home. In Automatic, the next firewood trip becomes eligible 60–120 observation seconds after the scene ends. Watering can pause between plants.
- Roof hops, pecks, splashes in a puddle, twig placement and grooming vary independently. Keep the sparrow's escape ahead of the cat's pounce. Use the falling drop to time the recoil after rain.
- In Automatic, wait 20–35 observation seconds after the sparrow leaves the screen before considering another roof visit. Exclude the last behavior when selecting the next one. This leaves the jetty, bath and feeder encounters independent.
- In **Sky and roof → Roof sparrow**, try seeds **16** for two hops, **46** for a long rest, **7** for a brief landing, **13** for preening, **4** for a peek over the edge and **10** for a turn above the tiles without landing. **Next** follows the selected bird's movements.
- Mallards feed one to four times away from the wait. The frog may let the insect escape. A second fish ripple stays out of the heron's hunt and the fisher's relocation. The fish responds only to the dragonfly's final pass.
- A cat can watch the lights or chase them. When it swats, one of the moth's close passes sets the time. The fox can sniff, the deer drinks until the light comes on, and the owl turns and blinks. The tracks and alarm cues stay tied to the visitors. The owl folds its wings against the body and plants both feet on the roof before turning. The osprey banks over the flock, then either stays aloft or reaches the water at 5.8 seconds. Debug steps cover both flight paths.

### Reproducing interactions

Choose the named scenario and tap **Set matching weather and time**. The first four favorites are at the top level. These checkpoints use the initial seed 21. Times are observation seconds in the Inspector.

**Sky and roof → Witch on a broom** shows a 15-second level crossing on the same 552-column grid as the cat and fisher. Pause and tap **Next** four times with seed **21** to see the rider centered on the moon at 8.5 seconds. The moon-facing edge catches light until it crosses the illuminated part of the disk. In Automatic, the witch visits more often at full moon and most often on the local night of April 30 into May 1. On that night a single pixel of fire and a wisp of smoke appear near the summit in the absence of rain and thunderstorms.

In **Water and reeds → Mallard flock**, seed **21** shows three adults flying in, landing from 4 seconds and taking off again. Seed **35** shows a pair paddling in and out. Under **Rare visitors → Osprey dive**, the rehearsal starts with adults already afloat so you can inspect their response.

For **Boat trip**, **Jetty fishing** or **Ice fishing**, change **Visit seed** after selecting the scenario. Use **10** for a full wait without a bite, **23** for five landed fish or **56** for five missed bites. **Next** steps through only the actual bites and the route poses.

| Chain | Menu | Scenario | What to check |
|---|---|---|---|
| 01 | Favorites | Sparrow & cat | The bird is clear by 7.45 s. A paw splashes, fish flee and the cat washes |
| 02 | Favorites | Fish & heron | Watch the left reeds at 1.85 s and the strike at 2.5 s. Seed 53 gives a distant splash and a change of fishing spot instead |
| 03 | Favorites | Boat trip | Watch the float at 30, 42 and 88 s. The sparrow lifts off on the return trip. The cat receives a fish at 110.3 s |
| 04 | Cabin and jetty | Jetty fishing | Bites occur at 22.7, 34.7 and 80.7 s. A fish tumbles from the bucket at 101.45 s. Rings spread at 102.2 s. The fisher comes back |
| 05 | Cabin and jetty | Whose jetty? | Watch the heron lift off at 1 s and land at 11 s. At 15.8 s it has given way and flies back to the reeds, landing at 25.4 s. With seed 22 the cat retreats and the bird lands back at 28.4 s |
| 06 | Water and reeds | Mallard family | At 33.5 s the adult flaps. The cat retreats and the last duckling catches up by 39 s. Watch the family pass behind the heron around 62 s |
| 07 | Water and reeds | Frog in the reeds | A dragonfly hovers over a pad. The frog jumps, resurfaces near the left reeds and dives again as the heron approaches. Watch the fry at 8.94 s |
| 08 | Cabin and jetty | Lantern and moth | At 6.07 s the cat swats on the second pass. At 10 s it watches from the lower panes |
| 09 | Cabin and jetty | Chasing fireflies | The cat follows the first light, the others scatter and a small frog by the jetty startles the cat |
| 10 | Cabin and jetty | First chores | A light and smoke precede the flight from chimney to jetty. The door opens for the cat |
| 11 | Cabin and jetty | Firewood | The heron lifts off at 7.8 s and flies left. The fisher finishes six logs and carries them home. The heron lands in the reeds at 57.6 s. Try seed 3 for a shorter three-log visit |
| 12 | Favorites | Boat trip | Enable **Rain in next hour** at 14.4 s. The line comes in, ducks move away and the fisher secures the boat. Actual rain still follows the selected weather |
| 13 | Sky and roof | After the flash | Lightning at 0.85 s precedes the startled flock, ducks closing ranks, the cat ducking down and a face in the window |
| 14 | Cabin and jetty | After rain | At 4.97 s watch a drop above the cat. At 5.37 s the cat jumps back and the sparrow escapes |
| 15 | Seasonal scenes | Snow from the roof | The bird lifts off before the slide. The cat jumps clear at 2.1 s. A mound remains |
| 16 | Rare visitors | Fox at the bank | Watch the windows dim, the fox retreat and the fisher inspect the prints at 14.6 s |
| 17 | Rare visitors | Osprey dive | A flock splits as the osprey banks. The sparrow hides, the mallards take off as the dive begins and fish scatter at impact |
| 18 | Seasonal scenes | Ice fishing | The fisher sits by the hole at 9.2 s. Bites occur at 24.6, 36.6 and 82.6 s. The cat can slip at 98.1 s unless it stays inside in severe cold. The hole remains visible throughout the walk home and for five more seconds, then fades over ten seconds independently of the tracks and the next action |
| 19 | Seasonal scenes | Fill the feeder | At 11 s one bird remains on the tray and the other is on the snow. Look at the right window |
| 20 | Rare visitors | Deer in the mist | The deer drinks, looks towards the light and pauses with the fisher at the threshold at 7.6 s |

### Further tools

The following table covers the broader tool plan, including features still to come.

| Control | Purpose |
|---|---|
| Pause, single frame, next decision, 1×, 5×, 10×, 60× | Advance observation independently of the forecast cursor. Keep ordinary forecast playback available. Show which clock is advancing |
| Seed, restart, replay, new visit | Repeat the same decisions with the same initial conditions and timed inputs, or request fresh small events for the same forecast time |
| Actor, place, action and pose | Place or hide an eligible character, force a branch or hold a pose. Explain rejected combinations such as a floating boat on ice |
| Trigger and encounter presets | Produce a splash, local gust, door light, sudden footfall or delayed thunder. Rehearse a rare visitor or a named chain without waiting for chance |
| Route and contact overlay | Inspect anchors, depth bands, routes, sight and disturbance zones, occupied places, clip masks and the current hull footprint |
| Actor inspector | Show current action, target, phase, next decision, relevant needs or flags, recent cue, cooldown and reason for waiting or leaving |
| Bounded decision log | Record both clocks, cause, actor, choice, skipped response, interruption and outcome. Clear on reset. Never write a production event history |
| Weather transition | Use a synthetic next sample or a short scripted change for rain starting, clearing, a gust or a storm. A constant day cannot exercise anticipation |
| Scale and cost checks | Compare 1× and integer zoom, short and tall grids, active and still poses. Show first visible action time and decision counts when useful |

Exercise the same scene code as production. Keep forced choices and diagnostic overlays in the Debug city only. [WeatherStore.updateScene](PixelWeather/WeatherStore.swift) saves the existing editor values. Keep transient playback, inspectors, seeds and logs separate from that saved model. Never persist a frame-by-frame simulation or leak overrides into a real city or widget.

## Delivery order

Each stage should leave a watchable scene. Keep unimplemented interactions ineligible. Add Debug controls and tests with the behaviors they exercise.

| Stage | Work | Evidence before moving on |
|---|---|---|
| 1. Baseline and clocks | Record current cost. Add the cheap plan, active session, seed, pause, replay, basic spot overlay and one cue | Two views of the same hour can differ in detail. A replay can reproduce a failure. No background work or start delay |
| 2. Existing inhabitants | Coordinate fish, roof bird and flock with weather and activity timing. Add a second perch, simple gust or smoke response, a disturbed water patch and lingering drops | Visible early action, no accidental duplication, no stale jumps on scrub. Preserve meteor and weather behavior |
| 3. Small prey | Add a few insect poses and connect them to fish and sparrow actions | One insect can cause a look, a chase or no response. No simulation of every gnat |
| 4. Cat | Add the final black cat poses, route to the jetty, warm spots, window, shelter and sparrow encounter | A safe failed pounce and an ignored bird both work. Chest and silhouette read at native scale |
| 5. Heron | Add shallow-water waiting, strike, relocation and a shared perch | A splash may draw a glance or a strike. Cat and heron can yield either way |
| 6. Fisher on land | Join window, door, hearth, shore path, chores, greetings and jetty fishing | Exactly one person, even while previewing another hour. Light and movement match the route |
| 7. Boat | Move the hull, board, row, fish, return, dock and react to incoming weather | No teleport during continuous viewing, no duplicate boat, aligned reflections and valid widget snapshot |
| 8. Water's edge | Add mallard family, frog, local firefly and reed reactions | Straggler reunites, frog evades, foreground and far shore stay distinct |
| 9. Traces | Add short-lived wetness, footprints, snow interactions, winter outings and supported props | Effects expire, snow covers tracks, switching city or surface clears incompatible traces |
| 10. Visitors | Add fox, deer, owl and osprey visits with forced Debug entries | Every guest can enter, react safely and leave. Offscreen state stays bounded |
| 11. Seasonal variation | Vary migration, nesting, seasonal chores and cold-weather appearances | Seasonal changes use existing inputs and preserve the original composition without multi-day storage |

Start by validating one small chain such as a sparrow bracing in a gust, moving away from the plume and landing on the jetty. Once the cat exists, that same landing can attract attention. Avoid building infrastructure for speculative behaviors ahead of the first visible result.

## Verification

### Repeatable checks

- Add offline checks alongside [Tests/Checks.swift](Tests/Checks.swift) and run `Tests/check.sh`. Keep the shared engine testable without networking or a running UI. Compare plans for identical inputs across processes, repeat actions with a fixed seed and check variation across several different seeds. Do not require two random visits to differ on every draw.
- Cover irregular first intervals, fractional seeks, local midnight, repeated or missing civil hours, polar light, season changes, a single cached sample and Debug's final midnight. Check rapid A → B → A seeks, rewind, app suspension, forecast replacement and place changes.
- Test each allowed branch, interruption and return independently. Force complete and shortened versions of the [twenty chains](CHARACTERS.md#twenty-possible-chains) as their participants arrive. Assert geography, safe outcomes, exclusive occupancy, expiration, release on cancellation and bounded cue counts. Compare the same observation at different render rates.
- Preserve the existing roof landing, hop, clearance, weather and fish arc tests. Test each order of arrival for permitted overlaps, the two-event supporting limit, and exclusion of conflicting actors. Keep a day-to-night seek from turning a jumping fish into a meteor.
- Exercise base and tall grids, both wind directions, boat endpoints, the entire route, shuffled gust phases, header masks, edges, shadows, rain, ice and the cabin windows. Check that a visible cat has exactly one chest pixel before occlusion, including mirrored poses.
- Keep existing pixel references useful with an explicit baseline rendering path or fixed fixtures. [PrototypeChecks.swift](Tests/PrototypeChecks.swift) assumes a particular boat footprint and palette exceptions. Update affected assumptions deliberately. Add separate references for new world poses. Review visual changes before replacing any fixture.
- Run `Tests/widgets.sh` for motion, settled frames and the size comparisons. It also regenerates tracked report images. Review the diff and retain only intentional changes. Verify selected hour, location isolation, Reduce Motion, the smallest crop, portrait and landscape, plus actual device behavior for widget transitions.
- Extend [UI tests](PixelWeatherUITests/PixelWeatherUITests.swift) for Debug controls, seeking and reset. Confirm that world activity cannot intercept forecast gestures and that leaving Debug restores ordinary behavior.

### Performance and experience gates

Measure release builds on the same device with the same forecast and scene before and after each stage. Include a slower supported phone. Compare cold open, warm return after seconds and after days, time to the first usable forecast, scroll and seek responsiveness, frame times, CPU, peak memory and widget rendering cost. Include dense rain, lightning, a busy shore and a quiet night. Separate network waits from scene work.

Watch repeated short visits as well as an accelerated run. Record first visible action latency, quiet intervals, coincident main actions, repeated openings, stale responses, log size and retained session count after many city switches. Review native-scale recordings alongside the counters. A decision invisible at 1× does not satisfy the short-visit goal.

If restoring continuity causes a perceptible hitch, simplify to a fresh, valid pose at open. If sustained cost rises, first remove invisible work, repeated decisions and avoidable terrain invalidations. Keep the forecast, stable frame delivery and a coherent still even when optional interactions must be skipped.
