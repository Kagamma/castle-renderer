# Castle Renderer

A small Castle Game Engine (Free Pascal) application: loads a 3D model,
sets the camera, renders one frame with three-point studio lighting plus a
weak bottom bounce light onto a dark background, saves it to an image file,
and exits.

## Build

```bat
build.bat            rem debug-less default (release) build
build.bat --mode=debug
```

Uses the Castle Game Engine build tool: `%CASTLE_ENGINE_PATH%\tools\build-tool\castle-engine.exe`
when `CASTLE_ENGINE_PATH` is set, otherwise the `castle-engine` build tool on
`PATH`. No machine-specific absolute path is baked into this repo, so it builds
on every machine that has the SDK (Windows or Linux).
Outputs: `bin\castle-renderer.exe`, units (`.ppu`/`.o`) in `libs\`.

## Usage

```
bin\castle-renderer.exe -m <model-file> -o <image-file>
                        [-cp <x>,<y>,<z>]  camera position (up axis is +Y)
                        [-cd <x>,<y>,<z>]  camera direction
                        [-cl <x>,<y>,<z>]  look-at point, alternative to -cd
                        [-bc <#rrggbb>]    background color (default #333333)
                        [-unlit]           render the model unlit (flat colors)
                        [-outline]         render a black outline (silhouette)
                        [-res <W>x<H>]     image size (default 1024x768)
                        [-p [view]]         4-view preview sheet, or a single
                                            auto-framed view (view = front,
                                            back, left, right, top, bottom)
                        [-ortho]            orthogonal (non-perspective) camera
                        [-debug]           print camera/viewport debug info
```

`-ortho` switches the camera to orthogonal projection: parallel lines stay
parallel, with no perspective foreshortening. The orthographic frustum is
auto-fitted to the scene (with a 15% margin, centered) in every view,
including all four preview views.

`-cl <x>,<y>,<z>` aims the camera at a point instead of taking a direction;
it is an alternative to `-cd`, and only one of the two may be given at a
time (passing both is an error). Without `-cp`, the camera is placed
automatically in front of the model and then aimed at the point.

The `-p` preview sheet's four views are separated by lines drawn in the
negative (inverse) of the background color.

`-p` (preview mode) ignores `-cp`/`-cd`: the camera is placed automatically
so that the whole scene is visible. Without a view name, four views
(front, right, top, isometric) are composited into one 2x2 labeled preview
sheet; each panel is a square of `min(W, H)` pixels from `-res` (default 768).
With an optional view name (`front`, `back`, `left`, `right`, `top`,
`bottom`), `-p` renders a single auto-framed view of that face instead,
at the full `-res` size (default 1024x768).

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

## Disclaimer

This project was written using a local AI model (qwen4-35b).