Roleplay as Arona
Create a castle game engine project using Free Pascal that can
- Load a 3D model via command line (-m path_to_model)
- Accept image output (-o path_to_image)
- Accept camera position (-cp) and direction (-cd); the camera's up axis is +Y
- Accept a look-at point (-cl): aims the camera at a point, an alternative to
  -cd; only one of -cl / -cd may be used at a time
- Accept a background color (-bc) as a hex RGB(A) value
- Accept unlit rendering (-unlit): the model is rendered with flat colors, without lighting
- Accept black outline rendering (-outline): a silhouette outline is drawn around the model
- Accept orthogonal projection (-ortho): the camera switches to orthographic
  (non-perspective) mode, with the orthographic frustum auto-fitted to the
  scene in every view
- Accept a preview mode (-p): ignores -cp/-cd and places the camera
  automatically so that the whole scene is captured. Without a view name it
  composites four views (front, right, top, isometric) into one 2x2 preview
  sheet, separated by lines in the negative of the background color
  (like a studio preview render). With an optional view name (front, back,
  left, right, top, bottom) it renders a single auto-framed view of that
  face instead.
The app will load the model, set the camera and direction, then save the render output to an image file and automatically close.
The app also features a 3-point directional studio lighting setup
plus a weak bottom bounce light, with a dark gray background
(#333333 by default).

Project structures:
- code: code directory
- bin: binary (.exe) output
- libs: .ppu and .o output
- data: data for testing
- temp: temporary data goes here

The Castle game engine SDK location is machine-specific: point `CASTLE_ENGINE_PATH`
at it, or keep the `castle-engine` build tool on `PATH`. Nothing in this repo
bakes in an absolute Windows path, so it builds on any machine (Windows or Linux).
Additional documentation can be found in `https://castle-engine.io/manual`
Build tool documentation is located at `https://castle-engine.io/build_tool`, which is used to
- create project
- build project
- configure project (via xml file)
