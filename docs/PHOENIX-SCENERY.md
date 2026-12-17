# Import Phoenix scenery

Open **Home → Flight → Import scenery** beneath the landscape selector. Choose a Phoenix installation,
site folder, `.pxf` or `.pxi` descriptor, or ZIP (including ZIP64). Large ZIPs are indexed without extracting
their contents. Select a result to load its six faces. Drag to look
around if the seams match, or use the numbered buttons to inspect the individual faces. Choose
**Install preview** to keep the scenery in the local library. Installed previews reopen even if the
source folder is disconnected. Removal asks for confirmation. Preview conversion uses up to
1024 pixels per face. Each source panel can be up to 32 MiB (33,554,432 bytes) before image decoding.
For ZIP members this limit applies to the extracted file. Image dimensions and formats are checked separately.

For the calibrated revisions of Airfield, Aircraft Carrier X98, Frönäs, Farmland and Aero Club
Dolores, install the preview and choose **Fly calibrated runway**. The importer verifies the site's
revision and six images. It starts the selected runway-capable airplane in the calibrated direction
using a fixed pilot eye and calm practice conditions.

**Airfield and Aircraft Carrier X98 are preview-only for the P-51D Mustang and the Mega Stick.** The
simulator cannot establish a stable idle start for these airplanes on those paved strips: the Mega
Stick's 26×12 three-blade propeller out-pulls the asphalt's rolling hold at idle. Choose another
runway-capable airplane or use them on Frönäs, Farmland or Aero Club Dolores.

The calibration uses estimated geometry and
contact properties. It covers the launch strip and leaves source terrain, obstacles, water and
landing fidelity unqualified. Other revisions remain available to preview, including recognizable
InfinityScape titles. The built-in landscape selector still controls ordinary Home flights.
[Compatibility and remaining work](plans/phoenix-scenery-import.md)

For bundled-field registration and release checks, see the [landscape developer guide](LANDSCAPES.md).
