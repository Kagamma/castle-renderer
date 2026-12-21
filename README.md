## Disclaimer

This project was done using a local AI model (qwen4-35b), without human input.

# Castle Renderer

A small Castle Game Engine (Free Pascal) application: loads a 3D model,
sets the camera, renders one frame with three-point studio lighting onto a
dark background, saves it to an image file, and exits.

## Build

```bat
build.bat            rem debug-less default (release) build
build.bat --mode=debug
```

Uses the Castle Game Engine build tool at
`S:\spaces\EngineSpace\castle-engine\tools\build-tool\castle-engine.exe`
(override with `CASTLE_ENGINE_PATH`-installed `castle-engine` on PATH).
Outputs: `bin\castle-renderer.exe`, units (`.ppu`/`.o`) in `libs\`.

## Usage

```
bin\castle-renderer.exe -m <model-file> -o <image-file>
                        [-cp <x>,<y>,<z>]  camera position (up axis is +Y)
                        [-cd <x>,<y>,<z>]  camera direction
                        [-bc <#rrggbb>]    background color (default #0f0f14)
                        [-unlit]           render the model unlit (flat colors)
                        [-outline]         render a black outline (silhouette)
                        [-res <W>x<H>]     image size (default 1024x768)
                        [-p]               4-view preview sheet
                        [-debug]           print camera/viewport debug info
```

The `-p` preview sheet's four views are separated by lines drawn in the
negative (inverse) of the background color.

`-p` (preview mode) ignores `-cp`/`-cd`: the camera is placed automatically
in four views (front, right, top, isometric), each auto-framing the whole
scene, and composited into one 2x2 labeled preview sheet. Each panel is a
square of `min(W, H)` pixels from `-res` (default 768).

Example:

```bat
bin\castle-renderer.exe -m data\castle.glb -o temp\castle.png -cp 14,9,-14 -cd -0.55,-0.38,0.55
```

Supported model formats: everything Castle Game Engine loads
(`.x3d`, `.x3dv`, `.wrl`, `.glb`, `.gltf`, `.obj`, `.stl`, `.dae`, `.3ds`, ...).
If `-cp` / `-cd` are omitted, the camera is placed automatically to frame
the whole model. With `-p`, a 4-view studio-style preview sheet is produced
instead (like `temp/castle_preview4.png`).

## Project layout

- `code/`  - Pascal source (`castle_renderer.lpr`)
- `bin/`   - executable output
- `libs/`  - `.ppu` / `.o` unit output
- `data/`  - test models (`cube.glb`, `castle.glb`, `test.x3d`)
- `temp/`  - rendered images and scratch files
- `CastleEngineManifest.xml` - CGE build tool project manifest