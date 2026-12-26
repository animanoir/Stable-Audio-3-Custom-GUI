# Ether

A Mac app for improvising sounds with [Stable Audio 3](https://github.com/Stability-AI/stable-audio-3). You describe a sound, combine it with others, redo the parts you don't like, and drag the result into your music program. Everything runs on your own Mac.

**This is a personal project.** I make Ether for my own use, around the way I work with sound. It isn't a product, it isn't supported, and it changes whenever I need something else. You are welcome to try it, copy it or take it apart. It isn't made by Stability AI, or connected with them.

![The main window of Ether in the Metalheart theme: the prompt and the chords above, the list of sounds, the sources and the settings in the middle, and the player below with a part selected](ether/screenshot.png)

## What it does

- **Text to sound.** The prompt goes to the model exactly as you type it. Nothing is added or filled in behind your back.
- **Three ways to start.** From the prompt alone, from up to five sounds in order (Sources), or from up to five sounds melted into one (Blend).
- **Harmony as a pull.** Write chords, choose a scale or borrow the notes of another sound, and the new one leans that way, as strongly and as loosely as you like. Nothing is retuned afterwards.
- **Redo a part.** Select one or more parts of a sound and make only those again. The rest stays as it was.
- **No clipping.** A sound that comes out too loud is turned down as a whole instead of being cut off. Files are WAV, 32-bit float, 44.1 kHz stereo.
- **A list of everything you made.** With favorites and a search, and each sound remembers its settings, so you can bring them back.
- **Drag and drop.** Sounds go from the list straight into Ableton or Finder, and audio files come in the same way.
- **Presets.** Save the prompt and all the settings together, or only the settings.
- **Every option within reach.** Length, steps, guidance, seed, variations, sampler, precision, LoRAs and more.
- **Help that suggests something.** The question mark beside a control explains it and gives an idea to try. There are ten for each.
- **Two looks.** Metalheart, flat and technical, and Aqua, a Mac from the early 2000s.
- **Models from inside the app.** Install them and check for newer versions. Nothing is downloaded until you press a button there.
- **CPU and GPU meters.** To see what a sound costs while it is being made.

How to use each of them, with the keyboard shortcuts, is in [ether/README.md](ether/README.md).

This is the same window in Aqua. You choose the theme in **Options…**.

![The main window of Ether in the Aqua theme, with brushed metal, blue buttons and a pale green display. Everything is in the same place as in Metalheart](ether/screenshot-aqua.png)

## Install it

You need a Mac with Apple Silicon, macOS 14 or later, and the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/animanoir/Stable-Audio-3-Custom-GUI.git
cd Stable-Audio-3-Custom-GUI
./optimized/mlx/install.sh      # the runtime that makes the sounds
./ether/build.sh                # builds ether/Ether.app
open ether/Ether.app
```

Keep the folder where it is, because the app works from it. The models take up several GB, and you can get them in **Models…** inside the app.

## What is in this repository

Ether lives in [`ether/`](ether). Everything else is the code of Stable Audio 3 by Stability AI, which Ether runs on. For its Python package, its command line and its training tools, see [the original repository](https://github.com/Stability-AI/stable-audio-3).

## License

The code is under the [MIT License](LICENSE), copyright Stability AI for the original. The models have terms of their own, the [Stability AI Community License](https://stability.ai/license).
