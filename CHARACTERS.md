# Inhabitants of the lake

[World rules and geography](WORLD.md) · [Implementation and verification](IMPLEMENTATION.md)

This is the proposed behavior catalog for Pixel Weather. It defines what each character can do, who can react and where an encounter can end. The **Today** column records what the current code does. Build the catalog in stages. A scenario that needs an unfinished prop, partner or route stays unavailable.

[Visual identities](#visual-identities) · [Allowed scenarios](#allowed-scenarios) · [Who reacts to whom](#who-reacts-to-whom) · [Twenty possible chains](#twenty-possible-chains) · [Tuning](#tuning-an-encounter)

## Cast

Counts describe the intended scale of a visit. Keep the same fisher and cat. Treat fish, insects, fireflies and distant birds as groups. The last four entries are rare guests.

| Inhabitant | Presence | Best conditions and places | Today |
|---|---|---|---|
| Distant flock | 1–12, sometimes a lone straggler | Day, sunset, clear sky and far trees | Groups of 1–5 with glides, sunset passes, seasonal wedges of 7–11 and startled flights after thunder or an axe blow |
| Sparrow | 1–3 | Dry daylight, ridge, eaves, jetty and branches | Braces on the ridge, pecks at beetles on the jetty, flees the cat, bathes after rain, delivers a spring twig and shares the winter feeder |
| Heron | 1 | Calm mornings and evenings, left foreground reeds, visits to the jetty | Stalks a splash, strikes, follows a frog, flees an axe blow, flies to the jetty and either yields to the cat or defends the perch |
| Cat | 1 | Around the clock, cabin side, especially warm surfaces | Rests, stretches, watches from the right window even after bedtime, greets the fisher, chases lights, meets the boat, washes a wet paw, slips at the bank, investigates the heron and can knock a bucket over |
| Fish | Local activity in patches | Open water, particularly morning and evening | Feeding jumps, droplets, paired rings above a moving shadow at night, schools fleeing a paw, beak or dive, bites and escapes |
| Fisher | 1 | Daytime outside, morning and evening chores, indoors at night | A passing silhouette in the left window at night, door, greeting, chopping wood, tending the hearth, lighting a lantern, inspecting tracks, watering flowers, filling a feeder, collecting the bucket and fishing from the jetty, boat or ice |
| Fireflies | Small groups | Warm, dry, calm twilight or night near reeds | Independent pulses near the reeds, a local scatter when the frog jumps and a group the cat can follow on the far bank |
| Mallards | 1–3 adults or a family | Daylight, open lake and banks | Adults paddle in or land mid-lake, then swim away or take flight. The nearer crossing features a pair in colder seasons or a mother with three young in spring and summer. She can wait for a straggler and warn the cat |
| Frog | 1–3 | Warm evenings, damp weather, small rock and reeds | Watches an insect, jumps, scatters nearby lights and resurfaces in the reeds and dives away from the heron |
| Insects | Individuals or a swarm | Warm daylight or a lamp after dark | A beetle, dragonfly, gnats, moth and butterfly tied to nearby actors or props |
| Fox | 1 | Night or dawn, forest edge, bank, winter crossing | Approaches from the trees, pauses at the house and turns back. Sniffs and flicks its white-tipped tail. Leaves tracks on ice |
| Stag or deer | 1–2 | Fog, dawn or dusk, distant clearing and waterline | Walks out, drinks at the bank, raises its head at a light and bounds away |
| Owl | 1 | Night, branch, ridge and low flight | Flies to the roof, blinks, turns to profile and leaves |
| Osprey | 1 | Daylight, open sky and fishing water | Banks, splits a flock, dives or passes high above the lake |

## Visual identities

Judge the silhouettes in a complete 276-column landscape first. Magnification helps place a single pixel. Keep hard edges, sparse colors, readable pauses and anatomical cues. Draw a new pose where a one-pixel change carries the gesture. Leave out faces and decorative detail that compete with the action.

| Inhabitant | Reference pose on the source grid |
|---|---|
| Fisher | Red cap with a brim, one dark eye in profile, orange sleeves, navy overalls and boots. An 8 × 14 sprite occupies 4 × 7 landscape pixels. The figure is six pixels tall in the doorway, bending or on the jetty. A lantern is a separate moving light |
| Cat | Black fur, two ears, raised thin tail while walking, curled or trailing tail at rest. An 8 × 5 sprite covers 4 × 2½ landscape pixels while walking or sitting. Exactly **one white half-grid cell** directly below the head when visible. It stays inside the head outline in both directions |
| Sparrow | Three pixels across and a movable head or wing pixel in the existing resting pose. A tiny hop or turn is enough |
| Heron | Slate wing, pale S-shaped neck, dark plume, warm bill and long legs. Pose B stands 19 pixels tall at the left reeds. Pose D crouches to 16 pixels to hunt. Trailing legs and folded neck in flight |
| Fish | Dark back, pale belly, forked tail. A suggestion of a head at the surface, then a pitched arc and a broken shadow |
| Mallards | Mid-lake adults are 8 × 4 afloat and 10 pixels long in flight. Look for the drake’s green head, pale collar and chestnut breast or the hen’s warm brown flank and dark eye stripe. Nearby adults are roughly 9 × 5 and ducklings about 4 × 3 with shorter wakes |
| Frog and insects | A crouch about 6 × 4, extended hind legs in flight, eyes above water. Butterfly about 5 × 4, dragonfly horizontal, moth a fleck of light |
| Fireflies | A bright point with a restrained halo. Keep the central reflection clear |
| Distant birds and osprey | A few strokes suggest changing wing angles. The osprey has a lean side profile, white crown, dark eye stripe and angular wings. It folds into the dive and reaches forward with its talons before impact |
| Fox | Reserve the rich orange animal coat and long, low, white-tipped brush for the fox. Longer muzzle and stride than the cat. Up to about 14 × 7 near the viewer |
| Deer | Slender legs, long neck, branching antlers on a stag. Fit the far treeline, roughly 8 pixels tall standing there |
| Owl | Stocky silhouette, two amber eyes, one in profile. The owl is 4 × 5 pixels on the ridge and six pixels wide in flight. Its face and chest keep the same colors. Broad wings fold on the return stroke |

The fisher and cat share the same fine grid. The fisher keeps one boot on the ground through four walking poses. Loaded arms stay steady. On the nearer boat the seated figure is seven pixels tall and leans with the oar. On ice the boots hang over the tackle box. A shadow crosses the lit panes of the left window. See [FisherSprite.swift](PixelWeather/Engine/FisherSprite.swift) for the poses.

The cat uses two cells per landscape pixel along each axis. These right-facing poses show the daylight silhouette on the porch. Mirror the whole pose to turn. A dot is transparent, `#` is fur and `W` is the chest. A few dark cells catch cool light on the jetty and at dusk. On the sill the middle two columns stay behind the window frame.

```text
Walk       Sit        Crouch     Leap       Rest       Sill
##...#.#   .....#.#
#....###   .....###   .....#.#   .....#.#   .....#.#   .....#.#
.#####W.   ##..##W.   .#######   ...#####   .#######   .....###
..##.#..   #..####.   ##.###W.   ######W#   .####W#.   #....#W#
.#..#.#.   .######.   ..#..##.   #....#..   ########   ##...###
```

The local scale study is `design/shore-studies/tuxedo/scale/place.png` when available. Column B sets the proportions beside the seven-pixel fisher. See [Cat.swift](PixelWeather/Engine/Cat.swift) for all poses and [landmarks](WORLD.md#landmarks-and-scale) for placement.

## Allowed scenarios

Each numbered entry is a finite family of actions. The alternatives named within it are the available branches. The [encounter table](#who-reacts-to-whom) and [chains](#twenty-possible-chains) describe how these families can meet. Character traits influence choices among eligible branches. They do not authorize a new destination or an improvised action.

An idle pose, looking without acting, giving way and returning to a safe resting place are always valid when physically possible. Interrupt for immediate danger or a closed route. Resume only if the original task and place still make sense. An encounter can end after any reaction. A failed hunt, a glance or an ignored sound counts.

### Distant flock

1. **Cross.** Enter from either side, fly alone, in a loose line or a wedge. Alternate strokes with short glides. Vary height, speed, spacing and effort with the wind. A low pass can leave a faint reflection.
2. **Regroup.** Split, let one bird fall behind, catch up and settle into formation or peel away to the trees. Circle above a sun-warmed slope before leaving.
3. **Return.** Pass the sun near sunset, descend behind the far trees or leave the frame. A seasonal migration can use a larger group in spring or autumn.
4. **Alarm.** A wood strike, delayed thunder or a predator can lift a group from the canopy. Break formation, turn or climb, then regroup or exit. A forest alarm is distinct from a leisurely clear-sky flight.

### Sparrow

1. **Visit.** Choose a free ridge tile, a safe spot beside the chimney, branch, jetty, feeder or unoccupied gunwale. Approach, brake, land, scan, hop, preen, shake, then move or depart. Keep one bird continuous across perches.
2. **Forage.** Peck at ground, grass, boards, crumbs or a beetle. Make a short flight after an insect. Drink or bathe in a shallow patch or a recent puddle.
3. **Shelter.** Seek warmth near the flue in cold weather. Brace in a gust, evade smoke, shelter under the eaves in rain or leave exposed places.
4. **React.** Watch a familiar person, approach scattered food, startle at a sudden step, cat, heron, owl or alarm flight. Move out of reach, wait and only then consider returning.
5. **Meet.** Feed alone or join one or two other sparrows, compete for a crumb, yield or displace a bird on a favorite perch. A spring visit can end with a twig delivered under the eaves.

### Heron

1. **Arrive.** Keep beating the wings low over the water, extend legs, flare wings and land in the shallows, on the jetty or on a vacant boat. Keep the fishing pose clear of posts and reeds.
2. **Wait.** Watch the water from the left reeds, balance on one leg, fold the neck, preen or take a slow step. The heron can wait much longer than the interval between other events.
3. **Hunt.** Stalk a fish or frog within reach of the left reeds, freeze and strike. Leave distant splashes to the fisher. Lift a small fish or miss and wait. A frog escapes. A miss can disturb other fish.
4. **Relocate.** Stretch the neck when approached. Step aside for ducks, warn the cat with open wings or leave. Run over the surface with a few splashes, cross the water and land elsewhere or depart. No visit to a fully frozen lake.

### Cat

The cat likes warmth, dry paws, the jetty and the fisher. It is confident about catching things and less confident about a full-grown heron. It can ignore an opportunity when comfortable.

1. **Rest.** Choose sun, shade in the heat, a warm roof, jetty, hearth or window. Curl up, doze with the head raised, twitch an ear or tail, wake, stretch, wash a paw and settle again.
2. **Patrol.** Walk a familiar path by the cabin, pause, sit upright, peer over the jetty, watch from the sill or return home. Use a hidden transition for any roof access that cannot be drawn convincingly.
3. **Play or stalk.** Follow a leaf, butterfly, moth or nearby light, watch a sparrow, frog or duckling, lower the body, creep, hesitate and spring or give up. Always miss living prey. A miss can end with elaborate grooming.
4. **Try fishing.** Track a nearby fish, reach over the edge with one paw, disturb the water, recoil from a splash and shake or lick the paw. Never enter open water.
5. **Greet.** Run out through an open door, follow for a few steps, wait for the returning boat, rub against legs, lean into a hand, beg, inspect an empty bucket or carry a small offered fish to a favorite spot.
6. **Investigate.** Approach a heron, back away or claim the vacated perch. Freeze at a deer, track an owl, arch at a fox, retreat from a guarding duck or investigate an unattended catch.
7. **Seek cover.** Dodge a roof drop, run under shelter in rain, leave the window at thunder, follow footprints cautiously on snow or recoil after a small slip near the shore. In cold weather prefer the lit window. Never follow the fisher across the lake.

### Fish

1. **Surface.** Show an occasional shadow, feeding ring or cluster of small ripples. Rise towards gnats, a low dragonfly, a drifting insect or a float. Activity can shift between a few patches.
2. **Jump.** Break the surface, follow an arc with a changing pitch and land with droplets and widening rings. A nearby fish may follow. Keep launch and landing clear of hull, boards, dry land and ice.
3. **Evade.** A footfall, paw, oar, dive, large moving shadow or strike can send fish deeper or towards reeds. Leave a short wake, quiet the disturbed patch, then allow feeding again.
4. **Bite.** Investigate, nudge, pull the float under, escape or become a brief catch. In cold water reduce activity. On ice only a scripted fishing hole can produce a catch.

### Fisher

The person glimpsed through the window, the figure on the path and the rower are one individual.

1. **At home.** Sleep, wake, move between rooms, eat, tend the fire, draw the curtains, pause at a window, turn lights on or off and retire. A rising fire can brighten the hearth and strengthen the plume. Retain the quiet overnight light.
2. **Cross the threshold.** Open the door, spill light on the path, step out with empty hands, a rod, wood or a lantern, let the cat through, close the door. Reverse on return. A lantern travels with its owner.
3. **Walk or rest.** Follow the bank, sit on the end of the jetty, watch the water, pause at sunset, look at fresh tracks or stop on noticing a deer. Leave by a known edge and return from a planned entrance.
4. **Do chores.** Fetch or split wood, bring it inside, scatter crumbs, fill a feeder, check a line, bail water, secure the boat or put loose items away before rain. In snow, clear a path or build a small snowman.
5. **Meet the cat.** Pause, bend, scratch behind the ears, offer food, open the door or walk on. An empty bucket can prompt a brief inspection and a disappointed departure.
6. **Prepare and depart.** Choose the jetty, a boat trip or staying home. Take a rod, approach the berth, optionally pull the hull close by a line, board, settle, untie and row to a permitted spot. Oars leave a wake. Stop and drift.
7. **Fish.** Settle in for a minute or two at the jetty, on the boat or at the ice hole. Adjust the rod and watch the float or line. A quiet visit can pass without a bite. On a lucky day the fisher can land five fish. Allow a mix of short and long pauses between bites, with a chance of losing each fish. Recast, change spots after poor bites or pack up. A rare large tug can rock the boat without capsizing it.
8. **Return.** Reel in, row back, slow, dock, tie up, step onto the boards, take or briefly leave the bucket, meet the cat and go inside. Increasing wind or rain can cut the trip short.
9. **Winter outing.** Collect a box, follow the snow path to a designated ice spot, open a hole, sit, fish, pack up and walk back. The cat can observe from the bank or inspect a catch at the edge.

### Fireflies

1. **Appear.** Fade in over foreground reeds in dry, warm, calm darkness. Drift around separate anchors, pulse independently, briefly synchronize or gather. One can rise or land on a stem. Reflect only the brightest points over water.
2. **Scatter.** Part around movement, dip into vegetation in wind, dim in rain and return gradually if conditions recover. A cat encounter requires a separate small group on the cabin side. The cat cannot reach foreground lights from the jetty.

### Mallards

1. **Cross the middle of the lake.** One to three adults paddle in from either edge or glide down to the center. Stagger the landings and leave short wakes. Swim out or run across the surface and take flight. A diving osprey sends the adults into the air. Keep families away from the flock and the osprey.
2. **Arrive and swim.** Paddle at four source pixels per second with short wakes. Follow the adult in a line. Sometimes let one youngster lag and catch up while the others wait. Drift, tuck a head under a wing or rest on land.
3. **Feed.** Tip tail-up, dive, resurface elsewhere, scatter fish, investigate a person with food or gather near the jetty. A nearby heron may give way.
4. **Protect and depart.** Steer clear of a boat, bunch at an alarm, place the adult between a youngster and a cat or fox, flap a warning, reunite and swim off. A departing flock runs over the water before takeoff. Leave in cold conditions.

### Frog

1. **Wait and feed.** Sit on a stone or by reeds, freeze in cover, watch an insect, snap at it or leap to another perch. Warm damp evenings and the end of rain favor appearances.
2. **Escape.** A step, paw or stalking heron can prompt a dive. Make a splash, resurface with just the eyes showing elsewhere, then settle. Hide in cold weather. A jetty encounter needs a far-shore frog.

### Insects

1. **Butterfly.** Flutter above grass, settle on a flower or reed, then dodge a paw or a bird.
2. **Dragonfly.** Hover over water, dart, abruptly change direction, perch or escape a fish or frog.
3. **Gnats.** Gather over a sheltered patch, attract feeding fish and disperse with wind, rain or a disturbance.
4. **Moth.** Circle a lit window or carried lantern, drift to the next light or lead the cat to the sill.
5. **Beetle.** Cross a board or plant, attract a sparrow and disappear into a gap.

### Rare visitors

| Visitor | Allowed visit and alternatives |
|---|---|
| Fox | Emerge from cover, sniff, drink, watch the house, stalk a frog or ducks, pause at a window silhouette or door light, pounce and miss, retreat. In winter cross the ice with a low tail and leave a trail |
| Deer | Step out of mist or trees, graze, drink, listen, raise the head at movement, hold a gaze, walk away or bound back into cover. A brief winter route can touch the far edge of the ice |
| Owl | Perch on a branch or ridge, face the viewer, turn to profile, scan, glide silently over the bank, cross the Moon or make a hunting pass. The sparrow stays safe |
| Osprey | Ride a thermal, circle, disturb a flock, descend, dive over open water, miss or lift a fish, then climb out of view. Leave a splash and a short quiet patch |

## Who reacts to whom

Read each row in both directions where applicable. A cue needs plausible distance, depth, timing and visibility or audibility. An animal may only observe. Responses can create the next cue. A glance never obliges a chase.

| Initiator and cue | Possible responder | Possible consequence |
|---|---|---|
| Fisher opens door or approaches | Cat follows or greets, deer raises its head, fox withdraws, heron steps away, frog dives | Fisher stops to pet, watches the clearing or continues |
| Fisher carries food or leaves a bucket | Cat begs or investigates, sparrows peck, ducks gather, heron watches | Offer a fish, drop a crumb, displace another bird or leave empty-handed |
| Fisher chops wood or walks through grass | Flock lifts, sparrow darts away, local fireflies part | Other birds look up or seek cover |
| Fisher rows, casts or returns | Fish scatter or investigate, ducks turn, heron yields, cat comes to meet the boat | Poorer bites, an open berth or a greeting |
| Cat approaches a sparrow, insect or frog | Prey freezes, dodges, flies or dives | Cat follows, misses, washes or looks away |
| Cat reaches for a fish | Fish flees, water splashes | Cat recoils, heron can notice the disturbance |
| Cat meets a heron or duck family | Heron warns or leaves, adult duck protects young | Cat yields or takes a vacant perch |
| Cat notices fox, deer or owl | Fox pauses, deer listens, owl relocates | Cat retreats, watches or returns to the window |
| Sparrow finds a perch or food | Second sparrow competes, beetle hides, cat watches | Fall of crumbs, short squabble or a change of perch |
| Heron approaches or strikes | Fish or frog escapes, nearby sparrow takes off, ducks avoid the spot | New splash, new target or a failed hunt |
| Fish feeds, jumps or panics | Nearby fish follow or flee, heron turns, cat leans, fisher adjusts cast | Activity shifts elsewhere, rings outlast the jump |
| Duck dives or a duckling falls behind | Fish scatter, adult doubles back, cat notices, heron yields | Family closes ranks or moves on |
| Insect approaches a perch, light or water | Frog, fish, sparrow or cat takes interest | A lunge, flight or chase interrupts another activity |
| Fireflies rise or scatter | Local cat watches, reed movement alarms frog | A failed swat, a dive or a return to quiet |
| Fox stalks or crosses | Ducks bunch, frog dives, deer listens, cat arches | Fox retreats or keeps walking, tracks remain |
| Owl or osprey passes | Sparrow hides, flock splits, adult mallards take flight at the plunge, fish dive | Birds regroup, water goes quiet |
| A flock flushes from the trees | Sparrow hides, heron straightens | A second bird takes off or simply watches |

## Twenty possible chains

Each chain has a [Debug rehearsal and checkpoints](IMPLEMENTATION.md#reproducing-interactions). Each arrow means “can lead to”. The complete sequence is never required. A chain may start halfway through when the viewer arrives. Later steps require the corresponding props, weather and participants. Use short versions during ordinary visits.

| ID | Possible sequence | Alternative or stopping point |
|---|---|---|
| 01 · Missed pounce | Beetle on jetty → sparrow pecks → cat creeps → sparrow flies → paw hits water → fish flee → cat washes | The cat merely opens an eye |
| 02 · Feeding patch | Gnats gather → fish rises by left reeds → heron stalks → strike scatters fish | A far-bank rise draws the fisher instead. A quiet float prompts a change of spot |
| 03 · Welcome home | Boat approaches → cat runs to jetty → sparrow moves to roof → fisher docks → cat rubs against legs → offered fish | Empty bucket, brief inspection and departure |
| 04 · Unattended bucket | Fisher leaves catch and goes indoors → cat checks the door, reaches up and tips bucket → fish slips back → fisher appears → cat scampers away | A rare branch. The cat can leave the bucket upright |
| 05 · Whose jetty | Heron flies from the left reeds to the jetty → cat approaches → heron straightens and spreads wings → cat backs off | Heron leaves first, cat settles in the spot |
| 06 · Straggler | Duckling lags → cat crouches → adult turns and flaps → cat retreats → duckling rejoins | Family closes the gap before the cat acts |
| 07 · Reeds | Dragonfly hovers → frog jumps off a floating pad → heron approaches → frog dives → fish scatter | Without the heron, the frog jumps from the right rock and disturbs the reed |
| 08 · Lantern | Dusk → fisher lights lantern → moth circles → cat swats → moth moves to window → cat sits on sill | Cat watches from the path |
| 09 · Warm night | One far-bank firefly rises → cat follows through grass → group scatters → frog dives → cat startles → lights return | A foreground group pulses undisturbed |
| 10 · First chores | Room lights → fire and smoke → sparrow leaves chimney for jetty → cat sees it → door opens → cat trots out | A gust alone moves the bird |
| 11 · Firewood | Cold → hearth needs wood → fisher visits pile and chops → birds flush → heron looks up and departs | Fisher brings in already split wood |
| 12 · Approaching storm | Wind rocks boat → fisher reels in → ducks give way → cat comes out → first drops send it back → fisher secures boat → windows light up | Skip the trip earlier or get caught by rain |
| 13 · Thunder | Lightning → delayed sound cue → forest birds lift → ducks bunch → cat leaves window → fisher looks out → calm | Choose just one startled group. No audio required |
| 14 · After rain | Eaves still drip → sparrow bathes → cat steps outside and approaches → roof drop lands → cat jumps → bird flies | The cat refuses to wet its paws |
| 15 · Roof slide | Roof snow + warming sun or hearth → small sheet slips → bird flutters, cat steps back → little mound | Only a few drops fall |
| 16 · Night visitor | Windows darken → fox crosses ice → cat at window → fox pauses and retreats → tracks remain → fisher inspects prints | Show just the tracks if recent context supports them |
| 17 · Shadow overhead | Osprey circles → flock breaks → sparrow hides → ducks take off as the osprey dives → splash → fish scatter → osprey climbs away | A high pass without diving |
| 18 · Winter fishing | Fisher takes box → footprints → cat follows to bank → hole and catch → cat reaches at water's edge, slips and retreats | Cat waits at the window |
| 19 · Feeder | Fisher adds seed → two sparrows compete → crumbs fall → one hops down → cat takes interest | Both birds feed and leave safely |
| 20 · Quiet dawn | Deer emerges from mist to drink → window lights → deer listens → door opens → person and deer pause → deer fades into trees | A light alone turns the deer's head |

Other optional discoveries fit the same rules. A large summer gathering of fireflies, wind dropping a twig or leaf, a spring delivery to a birdhouse, a snowman softening in sunlight or a fish briefly rocking the boat can reward observation. No one needs to keep the app open to unlock anything. Seasonal motifs can be sampled directly. They require no record of previous visits.

## Tuning an encounter

For a splash nearby, a heron is more likely to turn than to walk, more likely to walk than to strike, and can miss. For a distant splash the cat may ignore it entirely. Location, attention, fear, recent disturbance, familiar company, light and current activity can all be expressed as a few checks.

The original probability sketches are useful only as **conditional tuning examples**. For a nearby eligible heron, try 95% to notice, 60% to approach after noticing, 45% to strike after approaching and 30% to catch after striking. For an awake cat, try 85% to watch a nearby sparrow, 40% to stalk after watching and 50% to spring after stalking. A sparrow noticing a cat might leave immediately 90% of the time. In the remaining branch it must still escape before contact. Following a person outside might start at 35%, greeting a returning catch at 90%. Roll once at the decision point. These numbers are neither per-frame odds nor quotas.

Keep the simplest behavior that gives a readable result. Most events need only an eligibility check, a choice and an exit. Add a branch to this catalog before giving it to a character.
