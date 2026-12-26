The help tags of Ether. Every control has a heading, its key, the option it stands for, an explanation and ten ideas.
Each time a tag opens it shows the next idea. Edit freely, then run build.sh.

## Prompt
key: prompt
flag: --prompt
Describe the sound in English. It is sent exactly as you type it. Name what plays first, then the mood, then how it was recorded. The model reads 256 tokens, about 180 words; anything after that turns grey and is ignored. In Sources and Blend it may stay empty, and the line below the box says when it counts.

- Describe something that can't exist: "a choir made of ice, singing as it melts".
- Describe only the recording: "old cassette, narrow stereo, heavy hiss, distant room". The model decides what plays.
- One action, one material: "a heavy velvet curtain dragged over broken porcelain".
- Put two eras together: "1920s waltz orchestra through a 1990s drum machine, 96 BPM".
- Leave the box empty and press Generate. This is what the model makes when nobody asks for anything.
- Write it as a film cue: "the last minute before the lights go out, low strings, one struck bell".
- Describe a place instead of a sound: "an empty swimming pool at night, dripping water, far traffic".
- Give an instrument a body: "a cello that breathes in before every note, close microphone".
- Write one word four times, then once, with the same seed. Repetition is a volume knob for words.
- Ask for something you can use at once: "dusty drum loop, brushed snare, vinyl crackle, 120 BPM", Length 8.

## Presets
key: presets
A preset keeps the prompt and every setting in this window, sources and LoRAs included. Choose Save as Preset… to make one, and its name to get everything back. What was here before isn't lost: Bring Back Previous Prompt and Settings is in the same menu. Each preset is a small text file in Music/Ether/Presets.

- Untick With prompt when you save. You get a way of working, such as 2 seconds, 4 steps and 20 variations, to use with any words.
- Save a sound you like, change one setting and save that under another name. Switch between the two until you can say what the difference is.
- Save one called Wrong, without its prompt: Guidance -1, Starting noise 1.6, 3 steps. Put it on when everything sounds too polite.
- Tick Keep next to Seed before you save, and the preset always gives the same sound. Leave it off, and it gives you its relatives.
- One preset for each section of a track: the same BPM and Instruments in all of them, other Moods in each.
- Load five sources, untick With prompt and save. Now it's an instrument that you play with words.
- Save a treatment without its sources: Change 60% and a prompt about water. Then drop in anything and put it on.
- Save your settings for drums without the prompt, and use them for birds. They don't know what they were meant for.
- Save one when you start an evening and one when you stop. Next time, begin with the one you like less.
- Send one to a friend and ask for one back. Show Presets in Finder takes you to the files. Sources and LoRAs don't travel along.

## Avoid
key: avoid
flag: --negative-prompt
What you don't want to hear. It only works when Guidance isn't 1: at 1 the model never reads this box.

- "drums, percussion" with Guidance 3 gives you the harmony of a beat without the beat.
- "reverb, echo, distant" with Guidance 3 for dry sounds that stand right in front of you.
- "melody" keeps a drone from turning into a tune.
- Write the genre you always end up with. The model has to find another way.
- Set Guidance to 0 and this box becomes the prompt: you hear exactly what you were avoiding.
- Set Guidance to 0.5 to land halfway between both boxes. Try "church bells" above and "sub bass" here.
- "music" while you ask for an effect, so that a creaking door stays a door.
- "voice, singing" when wordless voices creep into an ambient piece.
- Copy your prompt here, change one word and set Guidance to 4. Only the difference between the two gets pushed.
- "clean, polished, professional" with Guidance 3, for a sound with dirt under its nails.

## Track type
key: type
flag: TrackType:
Says whether you want a whole piece of music, a single instrument or a sound effect. It adds a tag at the start of the prompt. Stability says that Music with Instrumental tends to give better, more coherent results.

- Choose Instrument and ask for "solo, dry, close microphone" to get a line you can layer in your own track.
- Choose SFX and describe a musical instrument being broken.
- Choose Music for something that isn't: "a factory at shift change, 120 BPM".
- Same prompt, same seed, all three types. Same words, three sounds.
- Choose Instrument for an object: "a door hinge played like a viola".
- Choose SFX and Length 2 for one-shots: impacts, clicks, swells.
- Choose Music with Length 4 for stings and logos.
- Choose Instrument and name one part: "only the hi-hat of a drum kit, swung, 92 BPM".
- Choose SFX and put the weather indoors: "snow falling inside a church organ".
- Leave it unset when you want the model to doubt whether it's hearing music or a machine.

## Instrumental
key: vocals
flag: VocalType:
Asks for music without a voice. This model can't sing words: when voices appear they are sounds without meaning.

- Tick it for beds under speech, where nothing should compete with the voice.
- Leave it off and ask for "whispered choir, no words" to use voices as a texture.
- Tick it and ask for a singer anyway. The contradiction can give you instruments that phrase like voices.
- Leave it off for "a child humming on an old phone line", then use the result as a source for strings.
- Tick it for loops you want to sing over yourself.
- Leave it off for "an opera singer very far away, wind", a voice you almost understand.
- Same seed with and without it, then both in Blend.
- Leave it off for "throat singing drone", a voice that needs no words.
- Tick it for styles that usually have a singer, such as soul, when you only want the band.
- Leave it off for "a crowd murmuring in a language nobody knows", for places that don't exist.

## Format
key: format
flag: Format:
How many are playing. Stability's own examples use Duo and Band. Any other word works too, with less certainty.

- Duo, with two instruments that never meet: "tuba, music box".
- Solo and "in a stairwell" for one instrument and a lot of air.
- Band and "playing kitchen objects".
- Orchestra with Length 3, for a single hit.
- Duo where one of them is a machine: "saxophone, dot matrix printer".
- Band and "in the next room", for music heard through a wall.
- Solo with an instrument that is never alone: "triangle".
- Orchestra and "tuning up", without a genre: the minute before the concert.
- Duo and "they don't listen to each other".
- Make something with Band, use it as a source, and ask for Solo: one player remembers the whole band.

## Genre
key: genre
flag: Genre:
One or more styles, separated by commas. Each gets its own tag, and the model mixes them.

- "Dub, Baroque": slow echoes around a harpsichord.
- Name a genre and deny its instruments in the prompt: "Techno" with "only wood and paper".
- "Field recording, Trap": a real place with hi-hats in the leaves.
- Put a genre on a small noise: "Horror" with "opening a jar".
- Invent one: "Submarine gospel". The model takes the words it knows.
- "Ambient, Drum and Bass" at 170 BPM: fast and still at once.
- Name a period: "1970s library music" tends to bring its tape and its room along.
- "Lullaby", then "Industrial", then both, with the same seed.
- "Gagaku, Shoegaze": long tones drowned in guitars.
- Swap the order. "Jazz, Metal" and "Metal, Jazz" don't give the same sound, even with the same seed.

## Instruments
key: instruments
flag: Instruments:
What should be heard, separated by commas. Objects and materials work too.

- "glass harmonica, sub bass": only the two ends of what you can hear.
- "typewriter, upright bass, brushes": a trio with a secretary.
- One instrument in three states: "piano, broken piano, toy piano".
- "hurdy-gurdy, TR-808": five centuries apart.
- Materials instead of instruments: "copper, wet clay, nylon thread".
- "theremin, kettle", and let them imitate each other.
- One thing only: "a single bowed cymbal", Length 30.
- An instrument and a place in the same list: "kalimba, rain on a tent".
- Say how it's played: "piano with bolts between the strings, cello played with a pencil".
- "church organ, breathing", for a building that is alive.

## Moods
key: moods
flag: Moods:
How it should feel. A few words, separated by commas.

- "tender, threatening": the two together are more interesting than either.
- "bored". Few people ever ask for it.
- Keep the seed and change only this: "hopeful", then "resigned".
- "three in the morning". A time is a mood too.
- "sacred, cheap": a chapel with plastic flowers.
- "holding your breath", for tension with almost nothing playing.
- "seasick", over a steady beat.
- "triumphant", for a spoon falling on the floor.
- "nostalgic for something that never happened".
- "clinical, precise", for dry, separate, exact sounds.

## Tempo
key: tempo
flag: BPM
Beats per minute. It goes at the end of the prompt, as in Stability's examples. For a loop, make Length a whole number of bars: at 120 BPM a bar of four beats lasts 2 seconds.

- 120 BPM and Length 8 make four bars. Turn on Loop in the player and leave it running.
- 90 BPM and Length 10.67 make four bars at walking pace.
- Ask for 240 BPM and write "slow". See who wins.
- 40 BPM for events instead of a beat: each one has time to die away.
- 174 BPM with "strings only, no drums": the speed stays in the bows.
- Give a tempo to something that has none: "waves on a beach", 75 BPM.
- The same seed at 100, 101 and 102 BPM, all three playing together, slowly drifting apart.
- 60 BPM and Length 60: a beat every second is easy to match to pictures.
- Write "7/8" with 140 BPM. It may not count right, and that can be the charm.
- 33 BPM and "a turntable slowing down".

## Chords
key: chords
flag: made by Ether
Write chords, such as Dm Bb Gm A, and the sound leans on them. They share the Length evenly, and the number beside them says how long each lasts. Write one twice to hold it longer, and - for a moment without a chord. Only the names of the notes count, not how high or low they are. An empty field turns this off.

- "Dm Bb Gm A" under "rain on a tin roof". The roof learns to sing.
- One chord for the whole sound: "Fm9", Length 60, and "a refrigerator in an empty house".
- "Dm - - -": one chord at the start, and then see how long the sound remembers it.
- Two chords that don't belong together: "C F#".
- Take the chords of a song you love, and ask for "ice breaking on a lake".
- "C5 C5 C5 Gb5": three times calm, once wrong.
- Select one bar in the player, write another chord in its place here, and press Redo Part.
- "Am/G Am/F# Am/F Am/E": the chord stays, and one note walks down through it.
- With "80 BPM" in the prompt and Length 12, four chords last four beats each. Turn on Loop.
- The chords of your track in Ableton, and a prompt that has nothing to do with it.

## Scale
key: scale
flag: made by Ether
Choose a root and a scale. What isn't in the scale is pushed away, and the root is pulled up a little. The sound chooses its own notes among the rest, and it may still slip outside now and then.

- D Phrygian and "a door that hasn't been opened for years".
- Whole Tone, for sounds that never arrive anywhere.
- The scale of your track, with 10 Variations and no other thought. Keep what fits.
- Hirajoshi and "a car park at night".
- Octatonic with "circus music", for a circus nobody should visit.
- The same seed in Major and in Minor.
- Pelog and "glass bottles in the wind".
- Lydian for a machine that is in a good mood.
- Write one scale in the prompt and choose another one here. They argue, and you get the argument.
- Locrian with "lullaby". It won't put anybody to sleep.

## Notes of a sound
key: notes
flag: made by Ether
The new sound borrows the notes of another one, moment by moment, but nothing of how it sounds. Drop a sound here from the list or from Finder, or right-click one and choose Borrow Its Notes. A short one repeats until the end, and of a long one only the beginning counts.

- Hum into your phone, drop the recording here, and ask for "a pipe organ under water".
- A loop from your own track, and "wind in power lines": weather in your key.
- Borrow from a choir and ask for "a motorway".
- Something without clear notes, such as rain. It has some, and now you'll hear which.
- Make a sound, borrow its notes for the next one, and so on, ten times. A game of telephone.
- Record a fridge, a bell or a street, and let a whole evening of sounds live in it.
- The same lender with five prompts, all played at once: an orchestra that rehearsed.
- Borrow from the sound that is also in Sources, and turn Change up to 90%: its body dissolves and its harmony stays.
- A lender with one held note, for a drone that everything else has to accept.
- Borrow from speech. Every sentence has a tune.

## Pull
key: pull
flag: made by Ether
How strongly the sound leans on its harmony. At 20% about one chord in three can be made out, at 40% about three in four, and at 100% all of them. The more it is pulled, the more the sound itself changes: rain begins to ring. At 0% it is off.

- One seed at 0, 20, 40 and 80%: you hear the harmony condense.
- 20% when you don't want anyone to notice.
- 100% on something without notes, such as gravel. It has to become an instrument.
- 40% for sounds that go under a melody of yours.
- 15% on ten Variations, and keep the one that disagrees most beautifully.
- 70% for a piano, which hardly changes its colour. 30% for a choir, which does.
- 80% with a chord that hurts, such as "C7b9".
- Pull hard once, use the result as a source, and make it again at 0%.
- Turn it up until the sound breaks, and go back by 10.
- 5%. Then ask someone else whether anything has changed.

## Looseness
key: loose
flag: made by Ether
How freely the harmony moves in time. At 0% each chord comes on time. At 50% they come a little early or late and melt into each other, and at 100% you can hardly say where one ends. When they come depends on the seed. With borrowed notes, it smooths them over time.

- 100% with four chords and Length 60: weather instead of a progression.
- 0% for something that has to sit on a beat.
- 50% with 5 Variations: each has its own idea of when to change.
- 100% with two chords a semitone apart, "E F". The seam is the best part.
- Keep the seed and go from 0 to 100% in five steps: a band that slowly falls asleep.
- 0% with sixteen chords in Length 8. It stumbles, and that can be a rhythm.
- 70% for a pad that goes under something strict.
- Borrow a fast melody at 100%: only its colour is left.
- 0% and 100% of the same sound, one left and one right.
- 30%, for a pianist who has had one glass of wine.

## Model
key: model
flag: --model, --dit
Medium makes music and effects, up to 6:20. Small Music and Small SFX are lighter, up to 2:00. The Base models are the same ones before their final training, which made them sound better and need 8 steps instead of 50. LoRAs are trained on them. Choosing one sets 50 steps and Guidance 7.

- Ask Small SFX for "a string quartet" and hear what an effects machine thinks music is.
- Same prompt, same seed, every model: a quick way to get relatives of a sound.
- Sketch with a small model, then use the sketch as a source for Medium.
- Ask Medium for one drop of water. Big model, tiny job.
- Small SFX and "a gong falling down the stairs".
- Medium with Length 380: one sound for a whole walk.
- Loops from Small Music, then Medium with Change at 65% to give them more body.
- A Base model with 10 steps instead of 50: unfinished on purpose.
- A Base model at Guidance 1 follows your words loosely. Good when you have no plan.
- Single sounds with Small SFX, then Medium and Keep and connect to build the scene around them.

## Blend
key: blend
flag: made by Ether
Put in two to five sounds, of your own or from any file, and press Generate: they come out as one. The slider beside each sound sets how much of it goes in. It doesn't matter in which order they are or how loud, and short ones repeat until the longest ends. The prompt may stay empty. If there is one, it steers the blend.

- A choir and a drum machine: something that sings in hits.
- The same room, recorded at noon and at midnight.
- A rhythm and a drone. Listen to which one decides when, and which one decides what.
- Your voice and a machine: a fridge, a train, a fan.
- Blend two sounds, then blend the result with a third. It isn't the same as all three at once.
- The five worst sounds in your folder.
- A very short sound and a long one. The short one repeats until it turns into a texture.
- Five parts of one song, selected in the player with Shift held down, and Use Parts as Sources.
- 10 Variations of one blend, then a blend of the best five.
- Something you love and something you can't stand.

## Melt
key: melt
flag: --init-noise-level
How far the model melts the blend together. At 0% the sounds are only pressed into each other: you still hear each one, and the prompt isn't used. At 50% they begin to share one body. At 90% they are one new sound, and at 100% only traces of them are left. The higher this is, the more the prompt counts, so with one, try 70% first.

- One seed at 0, 30, 60 and 90%: the whole way from many sounds to one.
- 0% is worth hearing too: a mix that no mixer makes.
- 100% with 10 Variations: ten answers to the same question.
- 60% with a drum loop in it, when the beat has to stay.
- 90% with two voices: a third person.
- A blend at 90%, put back in as the only sound and melted again.
- 70% and "one instrument, played by hand".
- 30% for sounds that already go together but don't touch yet.
- Keep the seed and go up by 5% at a time. At some point the blend changes its mind.
- The versions at 0, 30, 60 and 90% in Sources, one after another: a slow thaw.

## Amounts
key: amounts
flag: made by Ether
The slider beside each sound sets how much of it goes into the blend, and the number is its share. Loudness is evened out first, so a quiet recording counts as much as a loud one. At 0% a sound is left out. Double-click a slider to put it back in the middle.

- 90% piano and 10% rain: a piano that was left outside.
- One sound at 5%, like salt. You notice it when it's gone.
- Keep the seed and move one slider at a time.
- Five versions from 90:10 to 10:90, one after another in Sources: one sound turns into the other.
- Give the largest share to the sound you like least.
- A drum loop at 80%, then at 20%. Where does the beat go?
- The same sound in two places counts twice.
- Turn a sound down to 0 instead of removing it, and hear what it was doing.
- Set the sliders with your eyes closed.
- Write the shares down like a recipe, and cook it again with other sounds.

## Length
key: length
flag: --seconds, --duration
How long the sound is. The model plans for it: 2 seconds give a hit, 2 minutes give a form. Beats run to the very end; drones usually fade out before it.

- Ask for "a whole symphony" in 2 seconds.
- Ask for "a match being struck" in 60 seconds.
- 1 to 3 seconds with 8 Variations: one-shots for a sampler.
- 8 seconds at 120 BPM are four bars. Turn on Loop in the player.
- Same prompt and seed at 10, 20 and 40 seconds. It isn't one sound made longer.
- Half a second of "the smallest bell in the world".
- 300 seconds of "a room at night". Very long sounds tend to calm down.
- A drone that must not fade: ask for 40 seconds and use the 20 in the middle.
- One second of "orchestra", five times, all in Sources: a rhythm made of orchestras.
- Give an explosion 30 seconds and listen to what comes after.

## Steps
key: steps
flag: --steps
How many times the model refines the noise into sound. These models were tuned for 8. Fewer sound darker and blurred; more take longer and rarely add much. Base models need about 50.

- 1 step gives a dull, blurred ghost of the sound. Lay it under the finished one.
- 2 steps for drums that seem to come through a wall.
- The same seed at 1, 2, 4 and 8, all in Sources, one after another: it comes into focus.
- 4 steps while you look for a good seed, 8 once you've found it. You get a relative, not a copy.
- 3 steps and "old radio". The roughness fits.
- 16 steps for dense textures. Compare with 8 before you make it a habit.
- 1 step with Length 300: an enormous, vague cloud in a few seconds.
- 100 steps, once, to learn whether you hear a difference.
- A Base model with 12 steps instead of 50, for demos that should sound like demos.
- Make the same loop with 2 and with 8 steps and switch between them: a filter you don't own.

## Guidance
key: guidance
flag: --cfg, --cfg-scale
How hard the sound is pulled towards the prompt. 1 is what these models were tuned for, and the fastest. Above 1 they take the words more literally and Avoid starts to work. Below 1 they lean towards Avoid. Any value but 1 takes about twice as long.

- 3 when the model ignores a word you care about.
- 0 with an empty Avoid box: the model on its own, with only your seed and length.
- 0 with text in Avoid: the two boxes trade places.
- 0.5 with "rain" in the prompt and "applause" in Avoid. Halfway, they are the same sound.
- 8 with a one-word prompt, for a caricature of that word.
- -1 to run away from your own prompt.
- The same seed at 1, 2, 4 and 8, in Sources in that order: from a hint to an order.
- 2 for a little more obedience without much change in tone.
- 6 with Softening at 0% for loud, overdriven edges.
- 0.2 with a tune in the prompt and "wind" in Avoid: a melody you can barely make out.

## Seed
key: seed
flag: --seed
The number the noise starts from. The same seed and settings always give the same sound, so keep it and change one setting to hear what that setting does.

- Keep a good seed and change one word of the prompt. The gesture often stays; the material changes.
- Use your date of birth. Everybody has a sound.
- 100 and 101 have nothing in common. Seeds have no neighbours.
- One seed for a whole set of effects, so that they share something you can't name.
- Note the seed of a mistake you like, and ask for its opposite with it.
- Same seed, another model: two players, one score.
- Same seed, twice the length. Hear what survives.
- Leave it random and press Generate ten times without changing anything. Then choose with your eyes closed.
- Use a catalogue number, a postcode, a flight number. You'll be able to find the sound again.
- Keep the seed and raise Change by 5% each time over the same source: a slow morph, in slices.

## Variations
key: variations
flag: --batch-size
How many sounds to make in one go. Each uses the next seed.

- 8 footsteps of one second, so that nobody hears the same one twice.
- 5 variations, all in Blend with Melt at 20%: a crowd made of one sound.
- 5 variations in Sources, one after another: a theme that keeps changing its mind.
- 10 short ones while you make coffee.
- 4 versions of a loop. Switch between them every four bars.
- 6 takes of the same door. Real doors never sound the same twice.
- 3 variations, one on the left, one in the centre, one on the right: a very wide sound.
- 20 clicks of half a second. Choose by the shape of the wave, not by ear.
- Make 5 and use only the one you like least.
- 3 at Length 60 with "a room, nobody speaks". Three rooms.

## Sampler
key: sampler
flag: sampler_type
The way noise is turned into sound, step by step. Ping-pong is the official one for the fast models and Euler for the Base models. With the fast models, the other three come out louder and denser than intended.

- Euler with Medium is outside the manual: same idea, much denser.
- One seed through all four samplers: four performances of the same score.
- RK4 looks four times at every step. With 4 steps it does the work of 16.
- DPM++ on a Base model with 25 steps, to see if it gets there in half the time.
- Euler with 3 steps on Medium, for broken textures.
- Euler adds no new noise on the way, so small changes in the settings tend to stay small. Good for morphs.
- Ping-pong adds fresh noise at every step. Use it when the detail should be reinvented.
- A drone with Euler and its attack with Ping-pong, joined with Keep and connect.
- RK4 with 2 steps against Euler with 8: the same amount of work, different mistakes.
- A loud Euler version as a source for Ping-pong, Change 50%: pressure first, polish later.

## Softening
key: apg
flag: --apg
Keeps high Guidance from sounding harsh and overloaded. 100% is normal. Lower values let it get louder and rougher. It does nothing at Guidance 1 or below.

- Guidance 8 and 0%: everything at the front, nothing held back.
- Guidance 3 and 50%, for drums with an edge.
- 0% on a gentle prompt: "lullaby, music box", Guidance 6.
- One seed at 100%, 50% and 0%, in Sources in that order: a sound losing its temper.
- 100% for anything that has to sit under a voice.
- Guidance 10, 0% and one word in the prompt, for pure exaggeration.
- Make a sound at 100%, then redo only its first second at 0%: a rough attack on a smooth body.
- 30% on a sub bass. Check whether you hear it better on small speakers.
- Guidance 4 and 0%, then turn it down in your mix: presence without volume.
- Write "distorted" in Avoid with Guidance 6 and 0%. The settings argue, you listen.

## Starting noise
key: start
flag: --init-noise-level
How much noise the model believes it starts from, when there are no sources. 1 is normal. From 0.8 to 1.3 you get another take; under 0.5 the noise itself stays in the sound.

- 0.3 leaves a steady hiss shaped by your prompt. Ask for "waves" or "steam".
- 0.5 for sounds that seem to be heard through bad weather.
- 0.7 for something half formed: longer, blurrier, with fewer gaps.
- 0.9 on a prompt you know well: the same idea, slightly drunk.
- 1.2 when a sound is nearly right but too polite.
- 2 to see how far it goes.
- The same seed at 0.3, 0.5, 0.7, 0.9 and 1, one after another in Sources: a sound walking out of the fog.
- 0.4 with an empty prompt: as little information as the model can get.
- 0.5 on "tape loop, piano". The hiss belongs there.
- Take the result at 0.5 and use it as a source with Change 80%. The model cleans up after itself.

## Tail room
key: room
flag: duration_padding_sec
Hidden seconds the model works on after the end, which are then cut off. The official PyTorch version uses 6; the Mac version, and Ether, use none. It gives another take of the same idea, rarely a better one.

- Set it to 6 to work the way the official PyTorch version does.
- Same seed with 0, 2 and 6: three takes that agree on the idea and not on the details.
- When you like the prompt and the seed but not quite the result, nudge this instead of either.
- 1 second is enough to get a different sound. Use it as a second seed.
- 0 for loops: every second the model works on is one you hear.
- 30 on a one-second sound: the model plans half a minute and you keep the first second.
- 6 for a sound that will be continued later with Keep and connect.
- Try 0 and 6 on "a door slams in a stone corridor" and compare the echoes.
- Make two takes, 0 and 3, and layer them: a double track from a machine.
- Leave it at 0 for a week. Change it only when you're bored.

## Decoder
key: decoder
flag: --decoder
Turns what the model has composed into audio. SAME-L is the big one, made for Medium. SAME-S is smaller and faster. Automatic uses the one that belongs to the model. The music is the same with either; only the finish changes.

- One seed through both. Call SAME-S the demo and SAME-L the record.
- Medium with SAME-S, for quick sketches on a busy Mac.
- Small SFX with SAME-L: small ideas through a big lens.
- One decoder on the left, the other on the right. They differ just enough to feel wide.
- Decode with SAME-S, use it as a source at Change 5%, and repeat. A copy of a copy of a copy.
- Hiss and metal show the difference best: "shaker, brushes, rain".
- Long pieces: judge the form with SAME-S, then make it again with SAME-L and the same seed.
- Line up both versions and invert one in your editor. What's left is what the big decoder adds.
- Ask for "a breath, very close". Listen to which one breathes more.
- Use the version that sounds worse. Sometimes it sits better in the mix.

## Precision
key: precision
flag: --dit-dtype
The number format of the calculations. fp16 is the normal one. fp32 is more exact and uses twice the memory. Expect a difference some 50 dB below the sound, which you won't hear.

- One seed in both formats, one of them inverted: what's left is a very quiet ghost. Turn it up.
- That ghost, normalised, as a source: music made of rounding errors.
- fp32 to find out whether a strange noise is the model's idea or a rounding error.
- 100 steps in both formats. Small errors add up; see how far apart they end.
- fp32 with Guidance 10, where the numbers get large.
- Watch the memory meter while you switch to fp32.
- fp32 for the final version of something you'll release, if only for peace of mind.
- fp16 and another seed: a better use of the same time.
- Layer both versions. If you hear anything move, trust your ears and use it.
- Give a friend both versions without saying which is which.

## Decode in pieces
key: chunks
flag: --chunked-decode
Turns long sounds into audio piece by piece, which needs far less memory. The result is the same: the difference is about 100 dB below the sound.

- Leave it on and make 380 seconds of "deep sea, slow pressure" with your other apps still open.
- Turn it off with a very long sound and watch the memory meter.
- On, for a whole side of an imaginary record: three sounds of 6 minutes.
- On, when your session in Ableton or Logic is already full.
- Off, to check for yourself that nothing changes at the joins.
- On, for long sources: a five-minute recording at Change 70%.
- Off, on a Mac with plenty of memory, for sounds under a minute.
- On, with 10 Variations of two minutes: an evening of radio.
- Off once, on, and compare the two files. They should cancel out.
- Forget about it. It's here so that nothing is hidden from you.

## CPU and GPU meters
key: meters
How often the meters in the main window measure this Mac. Every bar is one measurement, and the number beside the graph is the average of the last second. More often shows more, and is some work itself: about 1% of one processor core at 10 fps, 5% at 60. Off hides them.

- 60 fps, Medium, Length 12: look for the small dips in the GPU graph. From one to the next is one step of the model.
- 1 fps shows the last minute, 60 fps the last second. Make the same sound with both.
- 60 fps, and watch the edges: the first bars are the model reading your prompt, the last ones turn the result into sound.
- Off, when you want to listen and not to look.
- 30 fps, then twice as many Steps. The green block gets longer, not higher.
- 10 fps while your set plays in Ableton, to see what a new sound asks of the machine.
- 60 fps, the same prompt with Medium and with Small SFX. How much longer does Medium think?
- 15 fps and Length 380: keep an eye on the memory meter near the end.
- 10 fps with Guidance 1, then with Guidance 3. Away from 1, every step is twice the work.
- 1 fps on battery. Watching is work as well.

## Keep models in memory
key: keep
flag: --free-models
How long the models stay loaded after the last sound. While they are, the next one starts at once. After that their memory, about 7 GB with Medium, goes back to your other apps, and the next sound has to load them again, which takes a moment.

- Until I quit, for improvising: change one word, generate, listen, change another.
- Only while working, when a big session in Ableton or Logic needs the memory.
- For 1 hour, and set a rule: ten sounds in ten minutes, no deleting.
- Only while working, for one long sound while you do something else.
- Until I quit, with Length 2: the machine answers almost as fast as you type.
- For 15 minutes, to play a duet: one sound from you, one from the model, take turns.
- Only while working, and watch the memory meter breathe in and out with every sound.
- Until I quit, while you raise Guidance one point at a time.
- For 1 minute, as a clock: when the memory meter drops, stop thinking and write the next word that comes.
- Until I quit, and hand the keyboard to someone who has never made music.

## Save sounds in
key: folder
flag: --out
Where new sounds go. The list in the main window shows the sounds of this folder, with the settings that made them. The folders you used before keep theirs: choose one again and its sounds are back. Presets work with every folder.

- One folder for each track you're working on. The list then only shows what belongs to it.
- A folder inside your Ableton project. Add it to Places in Live's browser, and drag from there as well.
- A new folder on the first of every month, to start with an empty list.
- A folder called Mistakes. For one evening, everything goes there and nothing is deleted.
- Choose the folder of an old session and bring back the settings of its very first sound.
- A folder in iCloud Drive: make sounds here, hear them on your phone on the way home.
- One folder for Medium and one for Small SFX. Give both the same ten prompts and compare the lists.
- An external disk, for long pieces. Ten minutes of sound take about 100 MB.
- A folder with next year's date in its name. Don't open it before then.
- A folder for two people: take turns, and answer the sound before yours.

## Play when ready
key: autoplay
flag: --play
Plays each sound as soon as it's finished.

- On, with 10 Variations: a radio station that only plays your prompt.
- Off, to look at the wave first and guess what it is.
- On, with your eyes closed. Don't read the prompt again until you've heard it.
- Off, while you're recording.
- On, with Loop in the player: each new sound takes over from the last.
- Off, to collect twenty sounds and hear them all tomorrow.
- On, with an empty prompt and a random seed: surprise yourself.
- On, in the next room. Which sounds make you come back?
- Off, when you share the desk with someone.
- On, with Length 1: ask, hear, ask again. A conversation.

## Theme
key: theme
How the app looks: its colours, its type and the shapes of the controls. Every control stays where it is and does the same. The change is immediate, in every window, also while a sound is playing.

- One theme for making sounds, another for choosing them. Change over when you stop adding and start throwing away.
- Write a prompt in each, without going back to the first. Which room made you write the stranger one?
- Describe the window you're looking at as if it were an instrument, and generate that.
- A rule for one evening: slow sounds in one theme, fast ones in the other.
- Change it while a loop plays, and touch nothing else. Does it still sound the same?
- Change it when you're stuck. The controls stay where they are, but you look at them again.
- One theme for each folder of sounds, so that you see at once which piece you're in.
- Let it be your clock: change it after every tenth sound, and take a break.
- Two people, two themes: whoever sits down changes it, and answers the last sound in the list.
- Take a picture of the window with the wave of your best sound in it. That's the cover.

## Sounds
key: sounds
Everything you make, the newest first. The field finds sounds by words in their name or prompt, in any order. The star beside a sound makes it a favorite, and the one above the list shows only those. Drag a sound into Ableton or into Sources, or right-click it for more. A loud sound is turned down as a whole, so that nothing is cut off.

- Mark first, judge later. Listen to twenty in a row with the arrow keys, press ⌘D for each that makes you look up, and only then ask why.
- Show only favorites and drag the first five into Blend. That is your taste, averaged.
- Search for a word you use all the time. The list is everything that word has ever meant to the model.
- Mark the worst ones instead. A folder of beautiful mistakes is a sample library nobody else has.
- Search for an instrument, then for a mood. A sound that turns up in both is a good source for the next one.
- Take the star off one favorite every time you add one. Ten is enough for a record.
- Search for a word you never wrote. If nothing comes up, that's your next prompt.
- Right-click an old favorite, choose Bring Back Its Settings and change only the seed. You get its siblings.
- Select several with ⌘ and use them as sources in one go, in the order of the list.
- Play the last sound of the list, then the first. That is how far you've come.

## Prompt Only
key: alone
flag: --prompt
The prompt makes the sound, with the settings on the right, and nothing else goes in. Sounds in the list stay where they are until you need them again. Sources starts from them, and Blend makes them into one. Only what is chosen here counts.

- Generate, then choose Sources and generate again with the same seed. The difference is what your sounds bring along.
- Write the prompt here until it works alone. Then give it something to work on.
- Describe the sounds in your list so well that you don't need them.
- 10 Variations here, then the best two into Blend.
- Keep a sound in the list that you never use. It's your opponent.
- A prompt of one word. With no sources, it has to do everything.
- The same prompt here and with one source: which one would you have made on your own?
- Make the first half here, the second from it.
- Ask for exactly what your source isn't, and keep both.
- Go back to it after an hour in Blend. Silence and a sentence are also a source.

## Sources
key: sources
flag: --init-audio
Start from sounds, in the order you put them in: the top one comes first. Drop in up to five, from the list, from Finder or from another program, or press Open File…, and drag them to change the order. Anything your Mac can play will do, even a rough recording or a film. To make them into one sound instead, choose Blend.

- Hum a bass line into your phone and ask for "upright bass".
- Beatbox, and ask for "brushed drum kit, small room".
- Record a fridge, a fan or a lift, and ask for "choir".
- Someone talking, with "marimba" as the prompt: the rhythm of speech without the words.
- Five slamming doors, and "taiko ensemble".
- A song you know with Change at 85%: only its shape is left.
- The same sound five times, with a prompt about something that grows.
- Turn the order of the five upside down and generate again with the same seed.
- Your last result as the only source, again and again. After ten rounds you're somewhere else.
- Drag a finger over the microphone. Ask for "ocean".

## Combine
key: method
flag: --init-audio, --inpaint-range
What happens to the sources. One after another joins them in order, and the model turns them into one piece. Keep and connect leaves them untouched and makes new sound for the gaps and for the rest of the length.

- One after another: kettle, train, turbine, and "one long machine starting up".
- One after another, from the smallest sound you have to the largest.
- Keep and connect between two pieces of music: it writes the bridge.
- Keep and connect with one source and a longer Length: it carries on where your recording stops.
- Rain, footsteps and a door, one after another, with a prompt about the room they share.
- One word said by three people, one after another, and "one voice, growing older".
- Keep and connect with the same sound twice. What happens in between, if it ends where it began?
- One after another at Change 50%: a collage with its seams sanded down.
- Keep and connect the first and the last word of a sentence. The model mumbles the rest.
- The same five sounds in both ways, and then in Blend. Three pieces.

## Change
key: change
flag: --init-noise-level
How far the result may move away from the sources. At 50% little changes. At 70% it's a new sound that still follows them. At 90% only a trace is left, and at 100% they are ignored. The higher this is, the more the prompt counts. High Guidance pulls away from the sources as well, so with it, go lower.

- 70%, a violin and "heavy metal guitar": one of Stability's own examples.
- 80%, your beatboxing and "lo-fi drums": another one.
- 75% to change the style and keep the tune.
- 25% with a prompt that has nothing to do with it: a faint tint.
- 90%: the source is only a rumour.
- One source at 30, 50, 65, 80 and 90%, then those five in order with Keep and connect: a journey away from home.
- 60% on a finished track, for a version by other people.
- 80% on a recording of a clock. It gives the time to whatever you ask for.
- 75% on your voice and "cello". Don't sing well, sing as if you meant it.
- 90% on silence. The model has to fill a room it was told is empty.

## Crossfade
key: crossfade
flag: made by Ether
How many seconds each source takes to melt into the next one, before the model works on them. 0 cuts from one to the other.

- 0 with five very short sources: a rhythm made of cuts.
- 4 with long sources: everything is always turning into something else.
- 0 at Change 80%: the model has to explain the cut.
- 2 between day and night: "birds, noon" into "crickets, midnight".
- 0.05 for joins that click softly, like tape.
- 3 between the same chord on two instruments.
- 1 between a voice and a wind instrument: somewhere in the middle, neither.
- 0, a sound and then silence, at Change 80%: how does it react to being cut off?
- 5 for a slow film dissolve, with a prompt about the second scene only.
- Try 0 and 3 with the same seed. Sometimes the cut is the better idea.

## Gap
key: gap
flag: --inpaint-range
With Keep and connect, the seconds of new sound between one source and the next. What surrounds a gap guides it more than the prompt does.

- 0.5 to hide the edit between two takes.
- 2 for a breath between two phrases.
- 8 between two songs in different keys. Listen to how it gets there.
- 4 between two words. A pause with something in it.
- 10 between a quiet and a loud sound: a build you didn't have to play.
- 1 between five drum hits: the model invents what the drummer did in the meantime.
- 6 with the prompt "silence, a room". Even nothing has to be made.
- 3 between a question and its answer, "a clock".
- 15 and a prompt about travelling, between two places you've recorded.
- The same two sources with 1, 5 and 20. Which gap tells a story?

## Redo a part
key: region
flag: --inpaint-range
Drag over the wave to select a part, and make only that part again. The rest stays the same, sample by sample. Hold Shift to select several parts. The model listens to what surrounds them, so describe the whole sound, not only the part. Very short parts stay close to the original.

- Redo only the ending until you find one you didn't expect.
- Select everything but the first second, and the same idea takes another road.
- Redo one bar of a loop, so that it doesn't repeat like a machine.
- Take out a wrong note by selecting only that note.
- Select three places and ask for "thunder in the distance".
- Redo the middle and keep both ends. The sound has to find its way back.
- Redo the same second four times and put the four versions in a row.
- Select a silence. Something was waiting there.
- Change the prompt completely, redo the second half: the story turns.
- Redo the first tenth of a second of a drum hit. A new stick, the same drum.

## Change in the part
key: regionchange
flag: --init-noise-level
How new the selected parts will be. At 100% they are made from nothing and only fit what surrounds them. Below about 90%, some of what was there stays: the lower, the more.

- 100% when you don't want to hear it ever again.
- 80% to keep the rhythm of a fill and change its drums.
- 50% to repair a part you nearly like.
- 75% over a voice: the same phrasing, someone else.
- 40, 60 and 80% on the same part, then choose without looking.
- 40% on the loudest second, with "distant" in the prompt.
- 80% on every second bar: a loop with two faces.
- 85% on the tail of a cymbal, with "glass".
- 45% again and again on the same part. It walks away in small steps.
- 100% on the first half, 70% on the second: from strange to familiar.

## LoRA
key: lora
flag: --lora
Small add-on files, trained on a particular sound or style. They only fit the model they were made for. Ether reads .safetensors files and mixes up to three.

- Two at half strength: two teachers who don't agree.
- One trained on your own recordings, with a prompt you would never write.
- A drum LoRA and "string quartet": bows that hit.
- Same seed with and without it, both in Sources, one after another.
- One trained on a voice, with "wind instrument".
- Leave the prompt empty. What does the add-on want to play by itself?
- Use it only to redo one part of a sound: a guest musician.
- A LoRA of your old demos, asked for "the album you never finished".
- Three at once, 30% each, for a style nobody trained.
- Record one object in every way you can, train on that, and ask for an orchestra.

## LoRA strength
key: lorastrength
flag: --lora-strength
How much the add-on counts. 0 turns it off, 1 is how it was trained, more exaggerates it.

- 0.3 for an accent instead of a costume.
- 1.5 when the training was too shy.
- 2 to hear what it really learned, mistakes included.
- 0.5 on two add-ons at once, to put you between two worlds.
- One seed at 0, 0.5, 1 and 1.5, in order, in Sources: a disguise put on slowly.
- 0.1, to find out how little is enough.
- Trade places: 0.8 and 0.2, then 0.2 and 0.8.
- 1.2 with a prompt that contradicts it.
- 0.7 for a series, so the sounds are family and not twins.
- Raise it until it breaks, then go back one notch.

## LoRA steps
key: lorasteps
flag: --lora steps=
The steps in which the add-on works. The first steps decide the form, the last ones the detail.

- 1 to 2: the add-on composes, the model plays.
- 6 to 8: the model composes, the add-on plays.
- One add-on in steps 1 to 4, another from 5 to 8: they pass the baton.
- 3 to 5: it only touches the middle, where form turns into sound.
- Only step 8: a last coat of varnish.
- Only step 1, at strength 2: a push, and then freedom.
- The same seed with the first half and with the second half. Now you know what it's good at.
- 2 to 8 when the add-on forces the same beginning on everything.
- 1 to 6 when it adds noise to the finish.
- With a Base model and 50 steps, 40 to 50: only the surface.
