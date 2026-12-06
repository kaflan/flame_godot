# flame_godot

A snowy Christmas night around a raymarched 3D campfire, made in Godot 4.8 (GL Compatibility).

**Play in the browser:** https://kaflan.github.io/flame_godot/

- Volumetric flame shader (`shaders/flame.gdshader`), ember-crack logs, sparks, smoke, snow
- Christmas tree, snowman, candy canes, presents
- Music-box medley of six public-domain carols, synthesized by `tools/make_music.py`
- Terrain via [Terrain3D](https://github.com/TokisanGames/Terrain3D) on desktop (MIT); the web build uses a built-in mesh fallback

Controls: drag to orbit, wheel to zoom, M music on/off, F fullscreen.

## Web build and deploy

Every push to `main` runs `.github/workflows/pages.yml`: it downloads Godot 4.8 beta4,
exports the **Web** preset (no-threads template, so GitHub Pages needs no special headers)
and publishes `build/web` to the `gh-pages` branch. You can also start it by hand from the
**Actions** tab (**Run workflow**).

Local build:

```sh
godot --headless --path . --export-release "Web" build/web/index.html
```
