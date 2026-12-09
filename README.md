# Flower Simulator

![Flower Simulator](docs/screenshot.png)

**Flower Simulator** is a small, contemplative 3D experience made with Godot 4: you are a flower. You can't walk, you can't run. All you can do is look around while the wind moves the grass, clouds drift across the sky and pollen floats in the sunlight.
I mean, you're a flower, what else could you do?

## Gameplay

- **Mouse**: rotate the view around the flower.
- **Esc**: release / recapture the mouse cursor.

That's it. You just stay rooted in an alpine meadow and enjoy the view.

## Features

- **Hand-crafted world**: a ~1.5 × 1.5 km landscape built with [Terrain3D](https://github.com/TokisanGames/Terrain3D). The flower sits on a small knoll in a meadow. Ahead of it a valley leads down to a small lake, rolling hills surround it, and a ring of mountains frames the horizon. Procedural mountains continue beyond the map edges.
- **Dense, animated grass**: about 30,000 grass clumps placed with the Terrain3D instancer. A custom shader adds wind sway with gusts, per-clump color variation, dry patches, base occlusion and back-lit translucency.
- **Shrubs and rocks** scattered across the meadow and the hills to add depth.
- **Custom sky shader**: approximate Rayleigh/Mie atmospheric scattering, a sun disk, and an animated cloud layer lit by the sun. The sun direction follows the scene's directional light.
- **Semi-realistic lighting**: AgX tonemapping, soft PSSM shadows, SSAO, aerial-perspective fog, light volumetric fog, glow and depth of field.
- **Small details**: the flower gently sways in the wind and pollen particles drift through the air.

## Requirements

- **Godot 4.7** (Forward+ renderer)
- **Terrain3D 1.1** (already included in `addons/terrain_3d`)

## Getting started

1. Clone the repository:
   ```bash
   git clone https://github.com/feulalorenzo/flower-simulator.git
   ```
2. Open the project folder with Godot 4.7. The first import may take a while.
3. Press **F5** to run the main scene (`scenes/world.tscn`).

## Project structure

```
assets/        3D models and textures (flower, grass, rocks, terrain textures)
materials/     Environment, sky, grass, rock and water materials (.tres)
scenes/        world.tscn (main scene), player.tscn (the flower), pollen.tscn
scripts/       Camera controller and flower sway
shaders/       grass.gdshader, sky.gdshader
terrain_data/  Terrain3D region data (heightmap, textures, instances)
addons/        Terrain3D plugin
```

## Tweaking the look

Most visual settings can be changed from the Godot inspector:

- `materials/environment.tres`: fog, tonemapping, SSAO, glow, volumetric fog
- `materials/sky_material.tres`: sky colors, sun size, cloud coverage and speed
- `materials/grass_material.tres`: grass colors, wind strength and gusts
- `materials/camera_attributes.tres`: depth of field
- The `Sole` node in `world.tscn`: sun direction, color and shadows

If performance is low, try lowering the shadow quality or disabling volumetric fog in `environment.tres`.

## Credits

- Terrain system: [Terrain3D](https://github.com/TokisanGames/Terrain3D) by Cory Petkovsek & Roope Palmroos (MIT)
- Terrain textures: [ambientCG](https://ambientcg.com) (CC0): Ground037, Rock023
- Rock models: from the Terrain3D demo
