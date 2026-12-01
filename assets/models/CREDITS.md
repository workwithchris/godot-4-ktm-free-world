# 3D model assets

## Road and parking cars

- Author: [Renafox](https://sketchfab.com/kryik1023)
- Model: [Grungy Little Car](https://sketchfab.com/3d-models/grungy-little-car-ba693b225f9a4070867ed3df3e59aebe)
- Original file: `old_car.glb`
- License: [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/)
- Attribution: Grungy Little Car by Renafox, used under CC BY-NC 4.0.
- The GLB is unmodified. Its scale and orientation are applied at runtime in
  `src/client/shared/world/road-vehicles.js`.
- Review the non-commercial clause before any commercial use of this site.

## Destination crowds: 3D person

- Author: [leandroluca404](https://sketchfab.com/leandroluca404)
- Model: [3D person](https://sketchfab.com/3d-models/3d-person-798ed33384a640779139afad49e02294)
- Original file: `person.glb`
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- Attribution: 3D person by leandroluca404, used for destination crowds under CC BY 4.0.

## Patan Dhoka lion

- Author: [Dystopia](https://sketchfab.com/Dystopia)
- Model: [Patan Dhoka Lion - Nepal Heritage](https://sketchfab.com/3d-models/patan-dhoka-lion-nepal-heritage-e664a8fbed2d45f78fa132762800ba15)
- Original file: `Patan Dhoka Lion 3D Model.glb`
- License: [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/)
- Attribution: Patan Dhoka Lion - Nepal Heritage by Dystopia, used under CC BY-NC 4.0.
- The GLB file is unmodified. Scale, orientation and seating on the plinth are
  applied at runtime in `src/client/places/patan/patan-lion.js`.
- Two copies are placed, mirroring the guardian pair that flanks the Patan Dhoka.
  The gate is not mapped in OpenStreetMap, so their position on the west boundary
  of the mapped pedestrian axis is an interpretation, not a surveyed coordinate.
- Review the non-commercial clause before any commercial use of this site.

## Previously used main character: Thanh

- Author/repository: [hmthanh/3d-human-model](https://github.com/hmthanh/3d-human-model)
- Original file: `Thanh.glb`
- Source revision: `ed0306f385f52f65b8c9a59f6dec86cdf17d159d`
- Retrieved: 14 October 2026, at the project owner's request.
- The GLB file is unmodified. Scale, orientation and skeleton poses are applied at runtime.
- The asset includes embedded textures and a skeleton, but no animation clips.

The inspected repository tree does not contain a license file. Do not label this
model MIT/CC0 merely because Three.js is MIT-licensed. Asset redistribution rights
remain unspecified by that repository; retain this provenance for a licensing review.

## Street characters (NPCs): Thanh and Tham

- Author/repository: [hmthanh/3d-human-model](https://github.com/hmthanh/3d-human-model),
  revision `ed0306f385f52f65b8c9a59f6dec86cdf17d159d` (same source as Thanh above).
- Files: `npc/Thanh-npc.glb` (from `Thanh.glb`), `npc/Tham-npc.glb` (from
  `assets/model/Tham.glb`), `npc/ThamColor-npc.glb` (from `assets/model/ThamColor.glb`), `npc/Ngoc-npc.glb`
  (from `TranThiNgocTham.glb`).
- Changed for the crowd: textures downscaled to at most 1024 px, face morph
  targets and teeth removed (about 1.3–2.3 MB each instead of 8–11 MB).
  Geometry, skeleton and UVs are unchanged. Heights, builds, clothing colours,
  grey hair and posture are applied at runtime in
  `src/client/shared/world/character-npcs.js`.
- As above, the repository has no license file; redistribution rights are
  unspecified and need a licensing review.

## Nexperience central Kathmandu landmarks

Ratna Park, Tundikhel, Dharahara, Rani Pokhari, and Ghantaghar were captured
from the local nexperience Basantapur scene. The export retains its geometry,
material assignments, and textures, with the ground meshes fitted to Godot's
terrain. Mapped footprints use data from [© OpenStreetMap contributors, ODbL](https://www.openstreetmap.org/copyright).

The reproducible capture command is documented at the top of
`tools/export_nexperience_landmarks.mjs`.
