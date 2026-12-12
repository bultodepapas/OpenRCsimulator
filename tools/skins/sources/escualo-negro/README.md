# Escualo Negro

`profile.png` is an original AI-generated airbrush master created for this
livery with OpenAI ImageGen. It is a 1536 × 1024 right-facing profile with a
charcoal back, black eye and two rows of ivory teeth.
SHA-256: `92c55c5b596cd7f4525e824b3ae03f77c941448ba0ea8971de6ddba558ac2493`.

The eye placement, dark dorsal surface and pale jaw draw on the
[Florida Museum white shark photographic profile](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/white-shark/).
The tooth shapes draw on the [Smithsonian upper and lower dentition plate](https://www.si.edu/object/drawing-shark-teeth-great-white-shark:siris_sic_14070).
These references were used for visual study. The distributed artwork is original.

[The canopy generator](../../build_hx700_escualo.py) projects the master onto
both sides of the production HX-700, tapers the jaw to the nose, and bakes the
collar, spine, fasteners and varnish response into the existing UVs. The HX-700
GLB SHA-256 is `88424432c8cbfbc7c7278aa9c72e2188e138aa3551c2c1cf815494db281ce764`.
[The blade generator](../../build_hx700_escualo_blades.py) draws an original
black 3K-style 2×2 twill, metal inlays and root collars on the main and tail rotors.
Run both with the pinned visual venv and `--check` to verify the shipped maps.
The boom and gear reuse the [shared CC0 material maps](../../../../app/assets/vehicle-paints/shared/LICENSES.txt).
