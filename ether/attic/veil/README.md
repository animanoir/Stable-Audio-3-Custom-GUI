# Ether

A Mac app for invoking sounds with Stable Audio 3. SwiftUI and Metal in front, the MLX runtime in `optimized/mlx` behind.

## Open it

Double-click `Ether.app`, or drag it to the Dock. If it isn't there, build it (needs an Apple Silicon Mac, macOS 14 or later, the Xcode command line tools, and `optimized/mlx/install.sh` already run):

```bash
./ether/build.sh
```

The first time you open a new build, macOS asks to let Ether into the folder the repository is in, such as Documents. Allow it: the models are read from there.

The app needs this repository to stay on disk. If you move the repository, or move the app out of it, Ether asks where the folder is when it can't find it.

## Use it

- **Words.** Type a sound and press Return. Commas make separate words. Drag a word nearer to make it stronger, further to make it fainter, and past the ring of dust to banish it. Double-click to rewrite it. The line under the figure shows the exact prompt.
- **Faint phrases.** Click one to call it in.
- **Pearls.** Pull down for more. Double-click to reset. The small tick marks the default.
- **Invoke.** Click the figure, the button, or press ⌘Return. ⌘. stops.
- **Again, in part.** Drag across the waveform, then invoke, to remake only that part.
- **Reshape.** Drop an audio file on the window, or right-click a past sound. The Change pearl sets how far to move from it.
- **Keep.** Sounds are saved as WAV in `~/Music/Ether`. Drag them straight into Ableton.

## Read the figure

Every sound has its own figure, drawn from its words and seed: two million grains of dust following a strange attractor. Its depth is time, so each slice is a moment of the sound, as wide as the sound is loud. The red slice is the moment you are hearing.

| Setting | What it does to the figure |
|---|---|
| Words | Near ones draw it towards them, banished ones repel it |
| Guidance | How hard the words pull |
| Length | From one broad leaf to a long ribbon |
| Steps | From soft to sharp |
| Change | How much of it dissolves back into noise |

While a sound forms, the dust leaves a cloud of noise for its place in the figure as the model removes noise from the sound.

## How it fits together

`engine.py` is a long-lived process that keeps the models loaded and speaks JSON lines with the app (`Sources/Engine.swift`). It reuses `run_generation` from `optimized/mlx/scripts/sa3_gradio.py`. `Sources/Seance.swift` holds the state, `Sources/Figure.swift` derives a sound's shape, and `Sources/Painter.swift` runs `Resources/Body.metal`.

It costs almost nothing when left alone. The figure comes to rest after 20 seconds without the pointer (4 if another app is in front) and wakes when you return. After five minutes without a sound, the engine gives back about 7 GB of memory and loads it again when Ether comes forward.
