# Ball/shield bonus sound design

The ball/shield bonus uses sound as a small **event grammar**. It does not try
to describe every movement. Shield control is silent, ordinary bounces are
reported selectively, and the most important events receive distinct sounds.

This chapter separates three kinds of evidence:

- **Code-established behavior** comes from request sites, state transitions,
  cooldowns, the Paula period formula and the AUD3 ownership path.
- **Perceptual interpretation** describes what the extracted signed 8-bit PCM
  sounds like to a listener. These descriptions are not recovered sample
  filenames.
- **Listening simulations** apply the recovered Paula period formula to the
  stored samples. They are not emulator captures.

The separate listening package and its exact identity are recorded in
[ball-shield-audio-evidence.json](ball-shield-audio-evidence.json). WAV files
are not included in this source/reference archive.

## 1. Audible vocabulary

Six effect IDs carry nearly all of the bonus game's audible meaning:

| Event | ID | Perceptual character | Player-facing meaning |
| --- | ---: | --- | --- |
| Ordinary shield deflection | `$0F` | Loud metallic gong or clang with a long decay | Successful block; ball reverses; 100 points |
| Graphic-kind-7 shield deflection | `$0B` | Short, dry, pitched comic bonk | Successful block of the special graphic; 100 points |
| Floor reflection | `$03` | Resonant wooden or rubbery bounce | Sparse motion punctuation; not every bounce is sounded |
| First body contact | `$11` | Short, hot physical thwack | The turn has been lost; spawning stops; shield is launched |
| Reaction path through pose `$2E` | `$0D` | Long segmented groan or whimper | Directional reaction move `$11` |
| Reaction path through pose `$2A` | `$0E` | Long pulsing groan or whimper | Directional reaction move `$12` |
| Later body contact after failure | `$03` | Generic resonant bonk | Secondary comic collision; no new failure or reaction |

The numeric IDs remain the canonical names in the source. The sound words in
this table are interpretations of the stored recordings plus their gameplay
use.

## 2. Entry and shield control are quiet

The bonus entry displays its scene message for 100 VBlanks before enabling
ball physics. It makes no dedicated ball-bonus sound request.

`ServiceBonusFrame` selects and draws the shield, but it does not call the
ordinary fighter-pose sound dispatcher. Therefore these actions are silent:

- moving the shield up or down;
- turning the defender;
- returning to the center position;
- holding a shield stance;
- pressing the control without making contact.

This distinction matters because the general pose-sound table contains entries
for poses that can also appear in the bonus. Those table entries do not make
shield control audible here. The mode bypasses that dispatch path.

The silence is functional. The player does not have to separate a continuous
movement noise from the sounds that confirm a block or announce failure.

## 3. A shield hit also confirms the score

For each ball, the program tests shield overlap before fighter-body overlap. If
one published contact image overlaps both, the shield result wins.

The successful-deflection path does four important things together:

1. marks the projectile as contact-handled for the rest of its life;
2. reverses its horizontal velocity;
3. awards 100 points;
4. requests `$0F`, or `$0B` when the graphic kind is 7.

There is no separate 100-point chime. The clang or bonk is the score-feedback
sound. The visible reversal, the score change and the sample all describe the
same event.

The permanent contact-handled bit also acts as audio debouncing. A projectile
that remains inside the shield image for several updates cannot retrigger the
clang every pass. It can produce at most one shield/body contact sound during
that lifetime, although later floor reflections can still request `$03`.

### Ordinary deflection: `$0F`

Most successful blocks use `$0F`. The sample has one strong attack followed by
a long metallic decay. The same recording is also used in a gong-like role
outside the bonus game. In this mode it reads naturally as a substantial
shield impact.

The long decay makes the block feel more important than a small collision
click. This is appropriate because it confirms both successful defense and a
score award.

### Graphic kind 7: `$0B`

Graphic kind 7 substitutes `$0B`, a much shorter and drier bonk. The source
proves only the numeric kind. It does not by itself prove the object's visual
identity or the historical origin of the recording.

The distinction is narrow and deliberate:

- kind 7 against the shield uses `$0B`;
- kind 7 against the fighter uses the normal body-hit path;
- kind 7 against the floor uses the normal bounce path.

The special graphic therefore receives its comic sound only when the player
successfully blocks it. Its score and rebound physics remain ordinary.

## 4. Floor bounces are selectively narrated

A floor reflection does not automatically make a sound. Effect `$03` is
requested only when:

- the reflected vertical velocity is nonzero;
- `BonusDeflectionSoundCooldown` is zero;
- `BonusImpactSoundCooldown` is zero.

After a sounded floor bounce, the impact cooldown becomes 10. At a nominal 50
eligible VBlank services per second, this is about 0.2 seconds before another
generic bounce can sound.

A shield deflection sets the deflection cooldown to 30, or about 0.6 seconds.
This protects the tail of the more important `$0F` or `$0B` sound from generic
bounce clutter.

The first body hit sets both cooldowns to 50, or about one second. This leaves
room for the physical thwack and the following human reaction.

Direct shield and body contacts do not test these cooldowns. The counters are
not a global sound mute. They establish this priority:

```text
successful block or body hit
        takes priority over
generic floor bounce
```

The game still simulates every reflection. It simply does not report every one
acoustically.

### Same-update arbitration

Object slots are scanned 4, 3, 2, 1, 0. For generic floor sounds, the first
qualifying object sets the ten-count cooldown. Later objects in the same scan
are then silent.

Direct contacts behave differently. They ignore the cooldown and write a
single mutable request latch. If several direct contacts occur before
promotion, later writes replace earlier ones. Physics and score changes still
happen for each object, but the audio system may compress them into one sample.

## 5. Missing the shield is a two-stage performance

The first body contact immediately requests `$11`, a compact physical thwack.
The same path then:

- sets `BonusPlayerHit`;
- stops future ball spawning;
- launches the shield as a falling object;
- zeros the colliding ball's vertical velocity;
- chooses reaction move `$11` or `$12` from ball direction relative to fighter
  facing.

The recovery loop uses custom bonus-specific sound logic:

```text
reaction move $11: $2C, $2D, $2E, $2F ...
                  pose $2E queues effect $0D

reaction move $12: $28, $29, $2A, $2B ...
                  pose $2A queues effect $0E
```

The audible event is therefore constructed in stages:

```text
body contact
    ↓
physical thwack ($11)
    ↓
directional recoil animation
    ↓
long groan or whimper ($0D or $0E)
```

The first sample answers “what hit the body?” The later sample answers “how did
the fighter react?”

### The vocal follows the animation

The three-count delay begins when the qualifying reaction pose is reached, not
at the original collision. Once queued, the counter needs three eligible
active VBlank services to expire. Promotion has already happened earlier in
the expiry VBlank, so the request normally waits for another VBlank before the
Copper handoff.

Under uninterrupted PAL service, this adds roughly 60–80 ms after the queue
operation, plus Copper timing. The total impact-to-voice delay is longer
because the animation must first reach pose `$2E` or `$2A`.

This makes the vocal feel attached to the visible recoil rather than embedded
inside the impact sample.

### The two layers replace one another

Effects use Paula channel AUD3. The thwack and the vocal are not independently
mixed. When the later reaction sound takes AUD3, it can cut off the remaining
tail of `$11`.

The intended impression is closer to:

```text
THWACK—aaagh
```

than to a thwack and scream playing on separate channels.

### The mapping is bonus-specific

The ordinary reaction-sound table would associate final pose `$2F` with `$0D`
and final pose `$2B` with the shorter `$0C`. The ball bonus deliberately queues
one pose earlier and uses the two longer effects `$0D` and `$0E`.

This is strong evidence of mode-specific direction. The failure sequence is
made more theatrical than an ordinary fight reaction. The two cries also
encode which directional recoil path occurred; they are not selected as random
variants.

## 6. The falling shield's first landing is silent

On failure, the shield receives:

```text
vertical velocity = -0.25
gravity           = 36/256 per update
floor             = 127
```

Its valid coarse starting Y positions are 32, 53 and 74. Exhaustive simulation
over all 256 retained fractional Y values gives the first floor crossing after:

| Starting Y | First floor crossing |
| ---: | ---: |
| 32 | 38–39 updates |
| 53 | 34 updates |
| 74 | 29 updates |

The body hit has just set both sound cooldowns to 50. Shield physics and those
cooldowns advance on the same eligible VBlank clock. Therefore the first
landing always occurs while generic `$03` output is still suppressed.

This prevents the falling shield from adding a clatter underneath the main
thwack-and-cry performance. A much later rebound could request `$03`, but slot
4 does not keep the post-hit drain loop alive, so the turn can finish before
that matters.

## 7. Later body contacts become comic bonks

Balls already in flight can still reach the fighter after `BonusPlayerHit` is
set. They do not:

- trigger a second failure;
- launch another shield;
- select a new reaction move;
- schedule another long vocal.

Instead, each later body contact reverses the ball's vertical velocity, marks
it contact-handled and requests `$03`.

The sound language therefore changes after the decisive hit:

```text
first body contact:   $11 followed by $0D or $0E
later body contacts:  $03
```

One human performance establishes failure. Additional collisions become comic
punctuation rather than repeated screams.

Existing balls can also strike the falling shield. Those direct contacts may
still request `$0F` or `$0B`, because the direct-contact paths do not obey the
floor-sound cooldowns.

## 8. The whole round rises in pitch

In game mode 5, `ProgramAudio3Sample` chooses this period:

```text
period = (420 - 2*BonusSpawnCount + (MasterVBlankTick & 7)) & $FFFF
```

On the initialized path:

- after ball 1, the period is 418 through 425;
- after ball 64, the period is 292 through 299.

A smaller Paula period means a higher and shorter sample. The early-to-late
change is approximately 5.8–6.5 semitones.

Approximate duration ranges are:

| ID | Early round | Late round |
| ---: | ---: | ---: |
| `$03` | 455–463 ms | 318–326 ms |
| `$0B` | 320–325 ms | 224–229 ms |
| `$0D` | 715–727 ms | 499–511 ms |
| `$0E` | 607–617 ms | 424–434 ms |
| `$0F` | 711–723 ms | 497–509 ms |
| `$11` | 266–270 ms | 186–190 ms |

The low three VBlank-tick bits add a small deterministic detune, so repeated
impacts are not perfectly identical.

The period depends on the current global spawn count. It does **not** depend on:

- the colliding object's age;
- ball speed or impact velocity;
- shield height;
- impact direction;
- which fighter body edge was touched.

An old ball that survives into the late round uses the current late-round
pitch. The audio describes overall escalation, not physical impact energy.

All effects use volume 64. There is no velocity-sensitive loudness and no
position-based stereo panning.

## 9. Effects also thin the music

Sampled effects temporarily own AUD3, which normally carries music voice 3.
While an effect is active:

- music voice 3 continues decoding in time;
- its hardware writes are redirected to dummy registers;
- its DMA commands omit the AUD3 bit;
- music channels 0–2 continue normally.

When the effect ends, voice 3 returns at its current musical position. Missed
notes are not replayed.

A collision is therefore emphasized in two ways:

```text
a sample is added
        +
one layer of the music temporarily disappears
```

This acts like primitive impact ducking without lowering the other three music
channels.

## 10. Requests are not guaranteed complete playbacks

The effect system has one foreground request latch and one VBlank request
latch. Neither is a queue.

Ball collision requests occur after the current VBlank's promotion step. They
normally begin after a later promotion and Copper handoff, which gives roughly
one video frame of pipeline latency.

Several exact consequences follow:

- Multiple direct contacts in one VBlank can collapse to the last retained ID.
- A delayed `$0D` or `$0E` can be overwritten by a later collision before it is
  promoted.
- A first-hit `$11` can be overwritten by another ball's later `$03` request in
  the same scan.
- A newly promoted effect can truncate a long clang or cry already using AUD3.

The source therefore supports claims about **requested** sounds more strongly
than a claim that every request is heard to completion.

## 11. Typical audible sequences

### Successful ordinary block

```text
music texture briefly thins
        +
large metallic clang ($0F)
        +
visible reversal and 100-point award
```

Generic floor sounds are then suppressed for about 0.6 seconds, protecting the
clang's decay.

### Successful kind-7 block

The same semantic event uses the short `$0B` bonk instead. It is a recognition
cue and a sonic joke, while the physics and score remain the same.

### First miss

```text
short body thwack ($11)
        ↓
shield flies away and recoil begins
        ↓
long directional cry ($0D or $0E)
```

Generic bounce sounds are suppressed for about one second, and the falling
shield's first landing is silent.

### Pile-up after failure

Remaining balls can produce sparse `$03` bonks and occasional direct shield
clangs. There is no second long reaction performance. Same-VBlank events may
collapse to one audible cue.

### Successful completion

The game awards 5,000 points and displays the completion message, but it makes
no dedicated sampled-effect request. Entry and successful completion are
primarily visual. The bonus game's sound is concentrated on interaction and
failure.

## 12. Limits

- Perceptual labels are not recovered original sample names.
- The exact recording sources and performers remain unknown.
- `$0B` is tied to graphic kind 7; the source alone does not prove that
  graphic's historical name.
- Early/late listening examples are formula-based simulations, not emulator
  captures.
- Nominal seconds assume uninterrupted 50 Hz eligible VBlank service; the
  counters themselves measure service passes.

For the lower-level request, Copper and interrupt machinery, see
[music and sampled sound](music-and-sound.md),
[effect runtime contracts](effect-runtime-contracts.md),
[effect samples](effect-samples.md) and
[ball bonus contracts](ball-bonus-contracts.md).
