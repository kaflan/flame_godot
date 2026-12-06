# flame_godot

A snowy Christmas night around a raymarched 3D campfire, made in Godot 4.8 (GL Compatibility).

**Play in the browser:** https://kaflan.github.io/flame_godot/

- Volumetric flame shader (`shaders/flame.gdshader`), ember-crack logs, sparks, smoke, snow
- Christmas tree, snowman, candy canes, presents
- Music-box medley of six public-domain carols, synthesized by `tools/make_music.py`
- Terrain via [Terrain3D](https://github.com/TokisanGames/Terrain3D) on desktop (MIT); the web build uses a built-in mesh fallback

Controls: drag to orbit, wheel to zoom, M music on/off, F fullscreen.

## Build the web version

```sh
godot --headless --path . --export-release "Web" build/web/index.html
```
The preset uses the no-threads template, so it runs on GitHub Pages without special headers.
