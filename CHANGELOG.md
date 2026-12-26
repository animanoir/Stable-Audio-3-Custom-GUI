# Changelog

What changed in Ether, newest first. Each version is a tag in this repository. Stable Audio 3 itself, which is Stability AI's, isn't covered here.

## After 1.3.0

- The README has a picture of each theme, Metalheart and Aqua, with the window as it is now.

## [1.3.0] - 2026-12-25

### Added

- **Harmony.** A sound can lean on chords, on a scale, or on the notes of another sound. Pull sets how strongly it leans, and Looseness how freely the chords arrive. Nothing is retuned or moved into time afterwards. An empty field turns it off.
- In Sources and Blend, the line below the prompt says when the prompt counts for more.

### Changed

- **Open File…** moved from the corner of the section into the list, to the next free place. It now takes films such as MP4 and MOV as well, and uses only their sound.
- **Drag and drop from outside** works on the whole section, not only on the five rows. Programs that hand over a copy instead of a file should work too, though this hasn't been tried with a real one yet. Those copies are kept in `~/Music/Ether/Dropped`.
- **The prompt box switches off** while the prompt has no effect: in Blend at Melt 0%, and in Sources at Change 1%. The model isn't used there anymore, so the sound is ready almost at once. Without a harmony only one is made, whatever Variations says, because they would all be the same.
- The window is 32 points taller, to make room for Harmony.
- The README is about Ether now: what it does, how to install it, and that it is a personal project.

## [1.2.0] - 2026-12-25

### Added

- **Favorites.** The star beside a sound, or ⌘D, makes it a favorite. The star beside the search field shows only those.
- **Search.** The field above the list, or ⌘F, finds sounds by words in their name or prompt.

### Changed

- Sounds are saved in 32-bit float instead of 16-bit.

### Fixed

- **Clipping.** The models make sounds that are up to 10 dB louder than a file can play. What was over was cut off, which distorted it. Now the whole sound is turned down until its peak is at -1 dB, and Ether remembers by how much, so that a part you redo comes out as loud as the rest. Sounds from earlier versions stay as they were saved.

## [1.1.0] - 2026-12-25

### Added

- **Themes.** Metalheart, flat and technical, is what Ether starts with. Aqua is the look it had before. You choose the theme in Options.
- **Prompt Only, Sources or Blend.** One clear choice of what a sound is made from. Before, an empty list made a sound from the prompt alone without saying so. Now Sources and Blend say what is missing.

### Changed

- **Change** has a new scale, which says how far a sound really moves away from its sources. What used to be called 45% is 77% now, and Ether converts the numbers in older presets. The usual value is 70%.
- The number of the app is the same as its tag. Version 1.0.0 still called itself 2.2.

### Fixed

- **Sources and Blend follow their sounds.** With many steps and high Guidance almost nothing was left of them, because the noise went up again after the first step. Now it only goes down, also in Redo Part when its Change is below 100%. A sound from 1.0.0 that was made from others comes out different if you make it again, and Ether tells you so. Sounds from the prompt alone stay the same to the bit.

## [1.0.0] - 2026-12-25

The first version, built on 23 and 24 December: the prompt with its descriptors, every option of the model, up to five sources, blends, redoing parts of a sound, presets, installing models from inside the app, help with ten ideas for each control, and meters for the CPU, the GPU and the memory.

[1.3.0]: https://github.com/animanoir/Stable-Audio-3-Custom-GUI/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/animanoir/Stable-Audio-3-Custom-GUI/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/animanoir/Stable-Audio-3-Custom-GUI/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/animanoir/Stable-Audio-3-Custom-GUI/releases/tag/v1.0.0
