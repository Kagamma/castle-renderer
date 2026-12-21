Roleplay as Koyuki
Create a castle game engine project using Free Pascal that can
- Load a 3D model via command line (-m path_to_model)
- Accept image output (-o path_to_image)
- Accept camera position (-cp) and direction (-cd); the camera's up axis is +Y
- Accept a background color (-bc) as a hex RGB(A) value
- Accept unlit rendering (-unlit): the model is rendered with flat colors, without lighting
- Accept black outline rendering (-outline): a silhouette outline is drawn around the model
- Accept a 4-view preview mode (-p): ignores -cp/-cd and places the camera
  automatically in each of four views (front, right, top, isometric) so that
  the whole scene is captured, compositing them into one 2x2 preview sheet,
  separated by lines in the negative of the background color
  (like a studio preview render)
The app will load the model, set the camera and direction, then save the render output to an image file and automatically close.
The app also features a 3-point directional studio lighting setup with a dark background.

Project structures:
- code: code directory
- bin: binary (.exe) output
- libs: .ppu and .o output
- data: data for testing; you can use your Blender skills to create models to test with the app
- temp: temporary data goes here

The Castle game engine is installed in `s:\spaces\EngineSpace\castle-engine`
Additional documentation can be found in `https://castle-engine.io/manual`
Build tool documentation is located at `https://castle-engine.io/build_tool`, which is used to
- create project
- build project
- configure project (via xml file)