# SC-08-R9 · East and west pit shelters

The default field has two separate 28 m shelters at X = −31 m and +31 m, each with six workbenches. Both already used the previous frame. At standing height their grey roof undersides filled the view, rafters met the front beam with little visible bearing, and the straight lawn edge looked freshly cut even beside the posts. The comparison shows each aisle from the same camera and lighting before and after. [Paired aisle photos](comparacion.jpg) · [Previous build](../SC-08-R8/README.md)

The lining uses warm pine with staggered board ends over the purlins. The weathered flight-line rails retain their own timber photograph. The upper roof has bronze-coated sheets with exposed zinc at the folds. The front beams splice over posts, the rafters seat on those beams, and knee braces and steel fittings meet the members they support. A clipped downpipe carries the rear gutter past the slab. [Roof and downpipe](cubierta.jpg) · [Eaves and post bases](encuentros.jpg) · [Wood and concrete sources](../../../../app/assets/landscape/pilot-station/PROVENANCE.json)

The plywood tables have eased edges, visible laminations and galvanized frames. Two fuel stations carry faint oil rings. The service cradle supports the aircraft at both foam pads. Folding chairs have shaped fabric, bound edges, hinged tubes and a back pocket. The grass grows in broken patches outside both slabs, with shorter shoots at the concrete and wider tufts along the back. It clears paths and paved equipment areas. [Workbenches and chairs](mesas-y-sillas.jpg) · [Grass sources](../../../../app/assets/landscape/vegetation/catalog.json)

Club photographs informed the furniture spacing and grass edge. The construction photographs show braced RC work tables and aircraft supports. The installed metal roof informed the colour of the upper sheets. [Barnyard Buzzards RC field, August 2023, page 8](https://bbmac.club/wp-content/uploads/2023/12/08-2023.pdf#page=8) · [Triad Aeromodelers starting tables](https://balsaandglass.com/images/LarryN/Misc/Starting_Tables.pdf#page=1) · [Coated Metals Group medium-bronze roof](https://www.houzz.com/photos/medium-bronze-standing-seam-metal-roof-contemporary-exterior-phvw-vp~50298550)

| Default field geometry | West | East |
| --- | ---: | ---: |
| Frame and furniture before, triangles | 6,346 | 5,614 |
| Frame and furniture after, triangles | 5,534 | 4,966 |
| Opaque frame and furniture surfaces | 1 | 1 |
| Verge at High, clumps / triangles | 108 / 2,700 | 103 / 2,540 |
| Verge at Balanced, clumps / triangles | 57 / 1,428 | 56 / 1,384 |
| Verge at Low, clumps / triangles | 0 / 0 | 0 / 0 |

The two aisle views used 451 and 421 visible draw calls before, and 457 and 427 after. The aisle and detail photos used the production field builder with Compatibility, High scene detail and 4× MSAA. The exteriors and the first row of workbench photos used the production world builder with Forward+ and native shadows. Both series were captured at 1920×1080 on Linux Mesa llvmpipe. Target GPU frame times remain unmeasured. [West field view](oeste.jpg) · [East field view](este.jpg) · [Capture settings, source hashes and checks](verification.json)

To reproduce the paired aisles, run the [shelter capture tool](../../../../tools/ground/capture_pit_shelter.gd) with a desktop renderer and pass `--out=<new directory> --views=west_aisle,east_aisle` after Godot's `--` separator. For the field photos use the [world view tool](../../../../app/scenery/capture_views.gd) at 1920×1080 with `--views=hangar_west,hangar_east --shadow_technique=native --shadow_quality=low --shadow_distance=near`.
