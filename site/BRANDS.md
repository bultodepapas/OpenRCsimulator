# Brand assets

Original SVG/PNG files under `assets/brands/` are unchanged copies from official brand downloads. Savox WebP display derivatives are described below. All marks remain the property of their respective owners and are not covered by the simulator's MIT code license.

The [project identity policy](../TRADEMARKS.md) governs official-versus-independent presentation; [licensing scope](../LICENSING.md) preserves existing rights and each partner's actual grant. This page records the partner-specific evidence, not permission for all forks or distribution channels.

## OpenAI

The OpenAI wordmark and Blossom SVGs came from the official [OpenAI logo package](https://cdn.openai.com/brand/openai-logos.zip), linked by the [OpenAI Design Guidelines](https://openai.com/brand/). The files are provided in black and white so a panel can use the original variant with suitable contrast.

| File | Mark |
| --- | --- |
| `assets/brands/openai/OAI_OpenAI_Wordmark_Black.svg` | OpenAI wordmark, black |
| `assets/brands/openai/OAI_OpenAI_Wordmark_White.svg` | OpenAI wordmark, white |
| `assets/brands/openai/OAI_OpenAI-Blossom_Black.svg` | OpenAI Blossom, black |
| `assets/brands/openai/OAI_OpenAI-Blossom_White.svg` | OpenAI Blossom, white |

The current project [README](../README.md) says OpenAI provides a ChatGPT Pro subscription in support of the maintainer's open-source projects, including OpenRC Simulator, and identifies Codex by OpenAI as an AI development contributor. Keep that attribution within this scope. OpenAI owns its name, logos, product names and other marks. Use the files as supplied, preserve clear space, and do not combine the primary wordmark with the Blossom. OpenAI's guidelines also say co-branded materials require approval from both brands and prohibit implying endorsement or confusing users about sponsorship.

No separate ChatGPT or Codex product icon was included in the official OpenAI logo package, so none is bundled here.

The website uses the official OpenAI Blossom beside the ChatGPT product name. Codex is credited by name, without inventing a product mark. Product names link to their official pages. The main sponsor credit describes the subscription support rather than manufacturer certification of this simulator.

## Savox

The Savox PNGs came from the official [Savox Logos Package](https://www.teamsavox.com/TeamSavox-Logos-Package.zip), linked on the [Team Savox Download Page](https://www.teamsavox.com/download/). The color variant was downloaded again on 2026-10-24.

| File | Mark |
| --- | --- |
| `assets/brands/savox/TeamSavox-Logo-Mono-Black.png` | SAVOX wordmark, black |
| `assets/brands/savox/TeamSavox-Logo-Mono-White.png` | SAVOX wordmark, white |
| `assets/brands/savox/TeamSavox-Logo-LightBG.png` | SAVOX wordmark, orange and black for light backgrounds |

The website uses `TeamSavox-Logo-LightBG.webp` on white tiles. The README uses that display asset in light mode and the unchanged `TeamSavox-Logo-Mono-White.png` in dark mode. `python site/prepare_assets.py --brands-only` crops excess transparent canvas while retaining 5% horizontal and 18% vertical clear space around the visible mark, then resizes to 768×171 with Pillow 12.3.0 and lossless WebP encoding. The official PNGs remain unchanged.

The project [README](../README.md#partners) records Savox's authorization to include representations of its products in OpenRC Simulator. The permission record in [D6-SAV-00](../docs/research/servos/D6-SAV-00/README.md) quotes the manufacturer's scope: “You have our permission to use Savox product representations in your project.” Keep the partner acknowledgment within that scope; do not imply manufacturer certification of simulator behavior. SAVOX marks remain Savox's property.


## SonicModell

Reviewed 2026-10-17. Danny Liew's reply to “SonicModell in OpenRC Simulator — Free Open-Source RC Collaboration” permits appearance, product names and branding of the models described in the request, including Skyhunter models, for the proposed simulator use. It excludes additional costs, financial obligations or liabilities for the manufacturer and does not extend automatically to its entire catalogue. The reply says the referenced models are no longer in production and offers no further support commitment. Original correspondence remains private in the maintainer's mailbox.

`assets/brands/sonicmodell/sonicmodell-logo.png` is an unchanged 350×59 official header logo downloaded on 2026-10-17 from [the manufacturer's website](https://www.sonicmodell.com/): [original PNG](https://www.sonicmodell.com/u_file/weblogo/fbb0fc46c2.png). No mark was recreated or recolored.

## Hitec RCD

Reviewed 2026-10-17. Shawn Spiker's 2026-10-16 reply to “Hitec RCD Transmitters + OpenRC Simulator — Open-Source Integration Collaboration” permits featuring servos published on Hitec websites, with links to its website and products. This follows the request for product names, public specifications and independently made simplified servo representations. Official CAD availability is a reference, not an express redistribution license. Social-media sharing requires separate coordination with Marketing. Original correspondence remains private in the maintainer's mailbox.

`assets/brands/hitec/hitec-radio-logo-footer.png` is the unchanged official footer logo downloaded on 2026-10-17 from [Hitec RCD](https://www.hitecrcd.com/): [original PNG](https://cdn11.bigcommerce.com/s-gatcxyxclp/images/stencil/original/image-manager/hitec-radio-logo-footer.png). No mark was recreated or recolored. The maintainer requested its use for manufacturer identification in the README and website. The servo permission does not explicitly grant a separate logo license; do not describe it as such or reuse it as the simulator's identity.

## Radiolink

Reviewed 2026-12-11. Radiolink's Marketing Supervisor replied to “RadioLink Transmitters × OpenRC Simulator — Open-Source Compatibility” and arranged a complimentary Mode 2 T12D development unit; reshipment is pending after a logistics return. The reply accepts listing compatibility and linking to Radiolink. It states that branded imagery, 3D models and trademarks need separate written permission. On 2026-12-11 the maintainer decided to publish the logo credit and Radiolink sponsor liveries; a request for that written confirmation is being prepared, and none is on record yet. Remove the logo or liveries if Radiolink asks. Original correspondence remains private in the maintainer's mailbox.

`assets/brands/radiolink/radiolink_logo.webp` (500×79, SHA-256 `b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d`) and `assets/brands/radiolink/radiolink-logo600.jpg` (600×600, SHA-256 `94767feb27ac607aba7dbfea43e3e9649fc4ce1229968a783853c8f9a0af85b0`) are unchanged official files downloaded on 2026-12-11 from [the manufacturer's website](https://radiolink.com.cn/): [header logo](https://radiolink.com.cn/icon/radiolink_logo.webp) and [square logo](https://radiolink.com.cn/icon/logo600.jpg). `radiolink-logo-dark.png` is a lossless crop of the square logo to the mark with 5% horizontal and 18% vertical clear space, used for the README's dark mode; no mark was recreated or recolored. The T16D on-screen transmitter image has its own record in [assets/ui/radiolink-t16d](../assets/ui/radiolink-t16d/README.md).

Stock liveries using the header logo: P-51D "Radiolink Red Arc" ([provenance](../app/assets/vehicle-paints/p51d-mustang-120/sources/SOURCE.txt)) and Extra 300 EP "Radiolink T16D" ([provenance](../tools/skins/sources/radiolink-extra-300-ep/README.md)).

## Jumper RC

Reviewed 2026-12-11. Jumper RC's marketing team shipped a radio for the maintainer's EdgeTX and simulator development; it arrived in November 2026. On 2026-11-15 the maintainer asked for written permission to use the Jumper name, logo and product images, and to credit Jumper RC as a hardware supporter without implying endorsement. No reply is on record. On 2026-12-11 the maintainer decided to publish the credit and logo; the Jumper RC T15, Verde Neón Carbono and Twin Porter Jump Run liveries carry the logo. Remove them if Jumper RC asks. Original correspondence remains private in the maintainer's mailbox.

`assets/brands/jumper/jumper-rc-logo.png` (658×256, SHA-256 `2a0acfe066285815e5d1a6fc722f886b61c7eec16a318e15494f89ad87a3f095`) is a byte copy of the livery decal source in `app/assets/vehicle-paints/avanti-s-a200/sponsors/`, the unchanged site header image from [the manufacturer's website](https://www.jumper-rc.com/) retrieved on 2026-11-14 (see that folder's `SOURCE.txt`). No mark was recreated or recolored.

## RadioMaster

Reviewed 2026-12-11. RadioMaster has not answered the 2026-10-13 simulator collaboration request; its sales team only forwarded a September 2026 EdgeTX hardware request to R&D. No permission, hardware or support is on record, so RadioMaster is not listed as a partner. On 2026-12-11 the maintainer decided to publish stock tribute liveries using the RadioMaster logo and to send RadioMaster the renders; remove them if RadioMaster asks.

These files were downloaded unchanged on 2026-12-11 from [the manufacturer's website](https://radiomasterrc.com/):

| File | SHA-256 | Original |
| --- | --- | --- |
| `assets/brands/radiomaster/radiomaster-logo-white.png` (1080×236) | `5e00dc55395c85dbdb08978196227b0a41d97825262c8a87d23f9d73f6c8d313` | [PNG](https://radiomasterrc.com/cdn/shop/files/RadioMaster_Logo_SVG_L-W_688284ab-0306-4f20-af4e-82810a1e18f1.png?v=1750067344) |
| `assets/brands/radiomaster/radiomaster-logo-white.svg` | `074b3bf5d24dd9fc447c2ccf0e39d778b896065b80873496231d0bfe5e1b9d92` | [SVG](https://radiomasterrc.com/cdn/shop/files/RadioMaster_Logo_SVG_L-W_x39@2x.svg?v=1750056129) |
| `assets/brands/radiomaster/radiomaster-logo-stacked-black.png` (450×450) | `b9479555b4576377c9635490560f9b6955cd58fb0e76be877411a2ca32a3bbdd` | [served as PNG at this .webp URL](https://radiomasterrc.com/cdn/shop/files/RM_logo__png_450x_87dbb5d2-482a-470b-b974-196b88eabd46.webp?v=1750056052) |

No mark was recreated or recolored. RadioMaster retains its trademark rights.

## Public acknowledgment scope

Reviewed 2026-10-24. The README and website also name these participants from the maintainer's private correspondence and tracking sheet:

| Brand | Written scope and presentation limit |
| --- | --- |
| FLYWING | Its 2026-10-18 confirmation permits product names, simplified exterior 3D models and real color schemes in the free project. The logo may appear in the README and website for attribution. `assets/brands/flywing/flywing-logo.png` is the unchanged [official storefront header logo](https://flywingrc.com/). Original 3D files stay outside the public repository and MIT license; forks gain no automatic asset rights. The aircraft introduction requires source attribution, an official product link and the prescribed simulation disclaimer. Authorization is revocable on 30 days' written notice. No FLYWING aircraft is integrated. |
| GEMFAN | Its 2026-10-19 reply permits names and simplified 3D representations of current and future propeller ranges in the free simulator, with brand credit and product links. It does not separately license a logo or CAD files. Integration is pending. |
| KONTRONIK | Its 2026-10-20 reply permits independently recreated product models and use of its name. No logo, CAD or confidential data was granted. Integration is pending. |
| Leomotion Drives | Its 2026-10-18 reply permits selected product representations under official names. Any model using its name or branding needs screenshot or render approval before publication. A credit and link are welcome; no logo license, financial sponsorship or equipment was offered. No product model is published. |
| REVOC Custom | Its 2026-10-20 reply welcomes a community-supporter credit, logo and website link in the simulator and on GitHub. `assets/brands/revoc/revoc-custom-logo.png` is the unchanged PNG from [REVOC's official download page](https://shop.revoc.eu/telechargement). A preview was requested; the public README and website now show the exact text and logo placement for review. A product or giveaway was offered for discussion only; none is promised. |
| Aloft Hobbies | Wayne Flower's 2026-10-23 reply says he posted the project link in the Aloft forum and offers knowledge and feedback. No brand, model or logo permission or financial support was granted. |

These acknowledgments do not claim completed integrations, financial sponsorship, delivered hardware, verified radio compatibility or manufacturer validation. Public acknowledgment uses no private contact details or mailbox links. Existing marks remain their owners' property, outside the MIT code license.

## OpenRC identity

The website, repository README, sharing artwork and simulator entrance use [openrc-refined.svg](../app/assets/branding/openrc-refined.svg). At the owner's request on 2026-10-24, the raster-traced edges were reconstructed as clean geometry, stray fragments removed, lettering regularized and the badge frame rounded with cubic curves. The segmented identity and colors are retained; the active badge reads BETA. [Branding source](../app/assets/branding/README.md) documents the active master and preserved original.

`python tools/branding/build_public.py` derives the transparent wordmark, dark README banner, social SVG and RC favicon without changing the refined master's paths. `--check` verifies them. The small favicon uses its R/C groups. `--raster` renders `assets/branding/openrc-social.png` at 1200×630 using the optional Playwright 1.61.0 package and its bundled Chromium. That PNG supports social crawlers which cannot display SVG. The master SVG stays authoritative.

The header and hero keep the white mark on the existing dark backdrop. The footer also uses a dark surface in both themes. Image dimensions reserve layout space; alt text identifies the project without relying on fonts or JavaScript. The existing entrance and reduced-motion behavior remain in place.
