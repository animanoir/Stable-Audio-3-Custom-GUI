# Ether

A Mac app for improvising sounds with Stable Audio 3. It has two looks: Metalheart, which is flat and technical, and Aqua, a Mac from the early 2000s. SwiftUI and AppKit in front, the MLX runtime in `optimized/mlx` behind. Everything runs on your Mac.

## Open it

Double-click `Ether.app`, or drag it to the Dock. If it isn't there, build it (needs an Apple Silicon Mac, macOS 14 or later, the Xcode command line tools, and `optimized/mlx/install.sh` already run):

```bash
./ether/build.sh
```

The first time you open a new build, macOS asks to let Ether into the folder the repository is in, such as Documents. Allow it: the models are read from there, and Ether waits until you do.

The app needs this repository to stay on disk. If you move one of them, Ether asks where the folder is when it can't find it.

## Use it

- **Prompt.** Sent exactly as you type it. Drag the lower right corner to make the box larger, over the rest of the window; Escape gives it its size back. What the model can't read anymore turns grey. While the prompt has no effect at all, as in a Blend at Melt 0%, the box is switched off and the line below says why. Clear empties the box, and ⌘Z brings the text back.
- **Preset.** Saves the prompt with every setting in the window, and brings it all back. Leave out the prompt or the sources when you save, and the preset works with whatever you have there. The menu also brings back what you had before.
- **Track type to BPM.** These write the descriptors the model was trained on into the prompt, where you can see and edit them.
- **Harmony.** The sound leans on chords, on a scale, or on the notes of another sound, while the prompt stays as it is. Write chords such as `Dm Bb Gm A`, which share the Length evenly (`-` is a moment without one), choose a scale, or drop a sound there. Pull sets how strongly it leans, and Looseness how freely the chords arrive. It is a tendency, not a grid: nothing is retuned or moved into time afterwards. An empty field turns it off.
- **Prompt Only, Sources or Blend.** What the next sound is made from. One of the three is always on, and only that one counts. Prompt Only takes the prompt and the settings, and nothing else: sounds in the list wait there, unused. Sources and Blend can't generate until there is a sound in them.
- **Sources.** Drop up to five sounds, from the list on the left, from Finder or from a music program, or press Open File… in the next free place. Every sound file that your Mac can play will do, and so will a film, of which only the sound is used. Drag them into order: top is the start. Combine them one after another, or keep them untouched and let the model connect them.
- **Blend.** The same five places, but the sounds come out as one. The slider beside each sets how much of it goes in, and Melt goes from hearing each of them to one new sound. The prompt may stay empty. If there is one, it steers the blend, and it counts for more the higher Melt is.
- **Player.** Drag across the wave to select a part, hold Shift to add more parts, and press Redo Part. The rest of the sound stays as it was, and the result is a new sound: the old one stays in the list. You can also open any audio file here by dropping it.
- **Sounds.** Everything you make, saved as WAV (32-bit float, 44.1 kHz) in `~/Music/Ether` or the folder you choose in Options. Click to play, drag into Ableton, and right-click to bring back the settings a sound was made with, or to borrow its notes for the next one. The field above the list finds sounds by words in their name or prompt. The star beside a sound makes it a favorite, and the one beside the field shows only those.
- **Options…** What belongs to the app and not to a sound: how often the CPU and GPU meters measure (1 to 60 fps, or off), how long models stay in memory, where sounds are saved, whether they play when they are ready, and the theme, Metalheart or Aqua. A theme changes how Ether looks, and nothing else.
- **Question marks.** Each explains its control and suggests something to try. There are ten ideas for each, and every visit shows the next one. They are in `Resources/Hints.md`, to edit as you like.
- **Models…** Installs models and checks for newer versions. Nothing is downloaded until you press a button there.

| Key | What it does |
|---|---|
| ⌘Return | Generate |
| ⇧⌘Return | Redo the selected part |
| ⌘. | Stop |
| Space | Play and pause, unless you are writing |
| ⌘O | Open files as sources |
| ⌘F | Find a sound |
| ⌘D | Add the open sound to the favorites, or take it out |
| ⌘U | Use the open sound, or its selected parts, as a source |
| ⌘S, ⇧⌘S | Save the preset, or save it under another name |
| ⌘, | Options |

Double-click any slider to go back to the usual value, which the small tick marks.

## Where each option is

| Option | Control |
|---|---|
| `--prompt`, `--negative-prompt` | Prompt, Avoid |
| `--model`, `--dit` | Model |
| `--seconds`, `--duration` | Length |
| `--steps`, `--cfg`, `--seed`, `--batch-size` | Steps, Guidance, Seed, Variations |
| `--init-audio` | Sources and Blend |
| `--init-noise-level` | Change in Sources, Melt in Blend (where 100% is a level of 0.83), or Starting noise in Prompt Only |
| `--inpaint-range` | The selection in the player, and Keep and connect in Combine |
| `--lora`, `--lora-strength` | LoRA |
| `--apg`, `sampler_type`, `duration_padding_sec` | Softening, Sampler and Tail room, in Advanced |
| `--decoder`, `--dit-dtype`, `--chunked-decode` | Decoder, Precision and Decode in pieces, in Advanced |
| `--free-models`, `--play`, `--out` | Keep models in memory, Play when ready and Save sounds in, in Options |

At the same `--init-noise-level`, Ether keeps far more of a source than the command line does. There the noise goes up again after the first step, so with many steps next to nothing of the source is left. In Ether it only goes down.

The model often makes sounds that are up to 10 dB louder than a file can play. The command line cuts off what is over, which distorts it. Ether turns the whole sound down until its peak is at -1 dB, and remembers by how much, so that a part you redo comes out as loud as the rest. Sounds from before version 1.2 were cut off as well. To make one again without that, right-click it, choose Bring Back Its Settings and press Generate.

The command line has nothing like Harmony. Writing chords into the prompt helps little: the chord that was asked for could be made out in 13% of the bars, against 6% when none was asked for. With a Pull of 20% it was 32%, and with 40% it was 73%. The more it pulls, the more the sound itself changes, which is least with a piano and most with something that has no notes, such as rain.

## How it fits together

`engine.py` is a long-lived process that speaks JSON lines with the app (`Sources/Engine.swift`). `pipeline.py` makes one sound, using the parts of `optimized/mlx/scripts/sa3_gradio.py`. `harmony.py` does the leaning: at each step it reads twelve notes in what the model has so far, and moves it a little toward the ones you asked for. How to read and move them is in `tuner.npz`, learned from 228 sounds made with Ether. `downloads.py` lists, checks and fetches models. `Sources/Studio.swift` holds the state of the app, and `Sources/Controls.swift` the controls. How all of it looks is up to the theme: `Sources/Theme.swift` says what a theme decides, and each one has a file of its own.

How a sound was made is in `.ether`, a hidden folder beside the sounds, with one JSON file for each. The favorites are a list of file names there, `favorites.json`.

Some programs have no file to drop and write a copy instead. Those are kept in `~/Music/Ether/Dropped`.

A preset is a JSON file in `~/Music/Ether/Presets`, named after the preset, which can be copied, edited or sent to someone else. Sources and LoRAs are only named in it.

Doing nothing costs less than 1% of a CPU core. After five minutes without a sound (or the time set in Options), the engine gives back about 7 GB of memory, and loads it again when Ether comes forward.

`attic/` keeps earlier designs that may come back. They aren't built.
