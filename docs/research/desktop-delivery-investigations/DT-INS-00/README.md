# DT-INS-00 | Installers at zero cost and the 2 GiB release limit

**Research snapshot: 16 December 2026.** Measurements on the public v0.6.6 packages plus web research read the same day. Nothing was built, signed, installed or published. [Installer plan](../../../plans/desktop-installers.md) · [Reproduction scripts](../../../../research/desktop-installers/README.md)

The owner's constraint for this study: no paid subscription, certificate or store fee for now.

## Findings

1. **The package is large because it repeats itself.** About 0.5 GB of each ZIP is the F4U Corsair stored 13 times. Compression that can look far back shrinks the 2.71 GB of game data to 1.11–1.17 GB, where the ZIP reaches only 1.89 GB.
2. **A Windows installer can be much smaller than the ZIP.** Inno Setup uses LZMA2 with a large dictionary, the same family that produced the 1.1 GB figure. This needs one confirming build.
3. **Free Windows trust exists through the Microsoft Store.** Individual registration is free, the Store signs and hosts the package, and Store apps get no SmartScreen warning. An unsigned `Setup.exe` on GitHub still works, with the same warning the ZIP has today.
4. **Free Mac trust does not exist.** Notarization needs the paid programme. The free options are a guided first opening, which needs an administrator, or a one-line Terminal install, which avoids the warning.
5. **GitHub will not raise the limit.** No plan changes it and there is no request process. Removing the repetition is the cheapest fix. Splitting into content packs and second hosts are the next steps if the game outgrows it again.

## What is in the package

Measured on `openrc-simulator-v0.6.6-macos-universal.zip` (1,951,814,244 bytes), whose game data is a separate 2,707,895,717-byte PCK. The Windows and Linux ZIPs embed a PCK of nearly the same size in their executables (2.81 and 2.78 GB uncompressed).

| Content | Files | Raw MB | In the ZIP (deflate) MB | With long-range compression MB |
| --- | ---: | ---: | ---: | ---: |
| F4U Corsair scenes, 13 paint schemes | 13 | 714 | 713 | 206 |
| All other imported scenes | 106 | 242 | 235 | 199 |
| Aircraft package proofs (`data/aircraft_models/proofs/*.bin`) | 119 | 395 | 266 | 114 |
| S3TC and BPTC textures | 337 | 853 | 199 | 199 |
| Other textures | 252 | 126 | 126 | 126 |
| Skin-kit ZIPs | 11 | 156 | 156 | 134 |
| Everything else (audio, fonts, scripts, data) | about 3,560 | about 220 | about 197 | not measured |

Columns are per group, compressed on its own: deflate level 6 and `zstd -3 --long=31`.

- **Corsair.** Each paint scheme is a complete 50–65 MB scene. A single one does not compress, but the 13 together shrink to 29% once the compressor can see the others. About 500 MB of every ZIP is this repetition.
- **Package proofs.** The [export plug-in](../../../../app/addons/aircraft_contract/export_plugin.gd) adds the reviewed authoring bytes to every package (AS-09). They cost 266 MB of each ZIP and repeat each other.
- **Skin kits.** Eleven ZIPs that only players who paint skins need. They are already compressed, so they cost their full 156 MB.
- **Texture formats.** No ETC2 or ASTC variants are shipped, so nothing is doubled there.
- **Exact duplicate files** are minor: 39 files, 20 MB.

## Compression of the whole PCK

| Method | Bytes | Share of raw | Time on 10 threads |
| --- | ---: | ---: | ---: |
| deflate 9, what the ZIP uses | 1,890,348,311 | 69.8% | 129 s |
| `zstd -3 --long=31` | 1,169,503,474 | 43.1% | 30 s |
| `zstd -19 --long=31` | 1,113,074,562 | 41.1% | 325 s |

The gain comes from the 2 GB look-back window, not from the compression level. Deflate sees 32 KB.

**Where this helps.** A Windows `Setup.exe` (LZMA2, solid, dictionary of 1 GB) should land near 1.1–1.2 GB. Confirm with one Inno build, including the memory needed to unpack. **Where it does not.** The ZIP format that every desktop opens without extra software cannot do this, and disk images compress in small blocks. Windows 11 opens `.7z` natively since 23H2 but slowly, Windows 10 does not, and macOS support is unconfirmed. For the ZIP and the disk image, the repetition has to be removed from the content itself.

## Windows without paying

| Route | Cost | What the player sees | Notes |
| --- | --- | --- | --- |
| **Unsigned `Setup.exe` on GitHub** | Free | SmartScreen: *Windows protected your PC*, then **More info**, **Run anyway**. Reputation restarts with every new file | The same friction as today's ZIP. PCs with Smart App Control on block unsigned programs with no per-app override; it turns on automatically on many new installs |
| **Microsoft Store, MSIX package** | Free for individuals since September 2025 | Install from the Store. No SmartScreen warning. Updates and parental controls come with the Store | Microsoft signs and hosts the package (25 GB limit). Needs an identity check, an IARC age questionnaire, a privacy-policy link and certification of up to three business days. Colombia's availability must be confirmed at sign-up. A 1.9 GB full-trust game in MSIX is untested here |
| **SignPath Foundation** | Free for open source | A signed Setup with SignPath Foundation as publisher. SmartScreen can still warn until reputation builds | Requires an OSI licence for all components. The mixed asset terms are the risk. Warzone 2100, OpenRCT2 and OpenRA are signed this way. Costs one application |
| **winget** | Free | `winget install` | Accepts an unsigned Inno installer over HTTPS that installs silently. It does not get past Smart App Control |

Not routes: Microsoft has no file-submission path that clears SmartScreen for consumers. Expensive certificates no longer skip the warning either. Microsoft's own signing service does not cover Colombia and is paid.

Inno Setup itself asks only commercial users to buy a licence.

## macOS without paying

Apple's fee waiver covers nonprofit legal entities, accredited schools and government only. There is no free notarization for an individual.

| Route | Cost | What the player does | Notes |
| --- | --- | --- | --- |
| **Ad-hoc signed disk image with a first-opening guide** | Free | Drag to Applications, try to open, then System Settings → Privacy & Security → **Open Anyway** and confirm with a password | Needs an administrator, so a child's account needs a parent once. One August 2026 test on macOS 26 reports a quarantined ad-hoc app being offered only **Move to Trash**. Test on our Macs before relying on this |
| **One-line Terminal install** | Free | Paste one line from the website. It downloads the release with `curl`, checks the SHA-256, and puts the app in Applications | `curl` does not mark files as downloaded, so Gatekeeper does not prompt. Common for developer tools. The same pattern is used by malware, so the script must be short, readable and hosted in the repository |
| **itch.io app** | Free | Install the itch app, then the game | Reports say its installs open normally. Unverified |
| **Someone else holds the Apple account** | Free to the owner | The normal notarized experience | Battle for Wesnoth is reported to sign under its fiscal host's Developer ID. A sponsor covering USD 99 a year has the same effect |

Homebrew's main tap disables apps that fail Gatekeeper, and its option to skip quarantine is deprecated, so a personal tap gains nothing.

Godot's own documentation still gives the `xattr -dr com.apple.quarantine` Terminal command for unsigned exports. It is a last resort for players who already downloaded with a browser.

## The 2 GiB limit

**What GitHub offers.** Each release file must be under 2 GiB. Total release size and bandwidth are not limited. The Enterprise documentation states the same figure, so no paid plan raises it, and there is no documented exception process. A 2026 community thread about a 2.8 GB file has no staff reply. A support request costs nothing and should not be counted on.

| Option | Effect | Cost and catch |
| --- | --- | --- |
| **Remove repeated content** | Corsair sharing one mesh: about −500 MB per ZIP. Proofs as digests or stored once: −150 to −266 MB. Skin kits fetched on demand: −156 MB. Together the ZIP falls to roughly 1.0–1.2 GB | Free and permanent. Each change belongs to its owner (aircraft liveries, AS-09 proofs, skin tools) and needs their tests |
| **Long-range compression in installers** | Setup near 1.1–1.2 GB with no content change | Free. Does not help the ZIP or the disk image |
| **A size budget in CI** | Catches the next regression. The inventory script names the largest groups per release | Free |
| **Content packs** | Base game plus packs loaded with `ProjectSettings.load_resource_pack`, each its own release file | Engine-supported. Needs a download screen and a rule for replay identity. Precedents: FlightGear fetches scenery on demand, Warzone 2100 keeps its videos as a separate optional download, Speed Dreams ships a base and an HQ package |
| **One shared data file** | The three platforms carry nearly the same 2.7 GB. One shared pack plus three small runtimes would cut each release from 5.8 GB to about 2 GB | Does not lift the per-file limit by itself, and a portable copy becomes two downloads |
| **A second host** | Microsoft Store (25 GB, Windows only), itch.io (limit raised on request, patch uploads with `butler`), SourceForge (used by FlightGear, Speed Dreams and Stunt Rally), GitHub's container registry (10 GB layers, reachable only by a script or installer) | Free. Another place to publish and verify each release |
| **Multi-part archives** | Any size | Poor for players: Explorer does not recognise `.7z.001`. Acceptable only as Inno's disk spanning, `Setup.exe` plus `Setup-1.bin`, the way GOG ships offline installers |

Not usable: Git LFS (10 GiB storage and bandwidth per month), GitHub Pages (1 GB site), Cloudflare R2's free tier (10 GB and a custom domain for production use).

**Urgency.** The macOS ZIP has 187 MiB left and the Windows ZIP grew 63 MB in five days. The Corsair change alone restores about 500 MB.

## Follow-up: 23 December 2026

Measured on the v0.6.15 macOS PCK and on a Linux pack exported from the working tree of that day.

| Step | Effect on each ZIP | Player-visible change |
| --- | ---: | --- |
| [One copy of each embedded texture](../../../../app/addons/scene_texture_dedup/post_import.gd) per imported scene | −486 MB | None. All 40 affected scenes compare equal in nodes, meshes, materials and texture bytes |
| [Kit models recompressed](../../../../tools/skins/compact_kits.py) | −51 MB | None. The expanded `.blend` files are identical |
| [Receipts instead of GLB copies](../../../aircraft/model-packages.md#regenerate-and-verify) in the package proofs | −302 MB | None. All 18 airplane families and every livery verify and load from the exported pack |

**The Corsair was large for a different reason than the first study assumed.** Its mesh is about 8 MB per scheme. Godot 4.8-beta2 builds a new Basis Universal texture for every material slot, so a GLB with 6 textures became a scene with 28. The repeats also took load time and video memory. That saving has not been measured in the running game.

**Result.** The exported Linux payload went from 2,642 MB to 2,162 MB unpacked with the last step, and deflates to 1.33 GB, for a ZIP of about 1.37 GB with the executable. Content added since v0.6.15 costs 127 MB, so without these steps the next ZIPs would have reached about 2.21 GB, over the limit. These are local packs. The three release ZIPs have not been built yet. [Export](../../../../app/export.sh) now refuses a scene with repeated textures.

**Saved Workshop builds.** The receipts changed `model_registry.gd`, whose hash is part of the MoonRunner X99 and electric Stik manifests. [Model lineage](../../../../app/workshop/model_lineage.gd) keeps builds pinned to the earlier manifests usable. Nine builds saved with the v0.6.15 code (stock, painted and lit, for those two and the Ugly Stik as control) behaved the same before and after: they open, ask for the appearance review and then compile to the same aircraft, in the source tree and in the exported pack. The review itself is not new. The lighting work since v0.6.15 already asks for it on every aircraft, and bundles exported by v0.6.15 are refused for the same reason.

**What remains**

- **Corsair schemes** still repeat 70 MB of geometry and 36 MB of textures between files.
- **Unused files are a small factor.** A search that follows scene dependencies left about 10 MB without a literal reference, and most of that is loaded through composed paths. The likely exceptions are the individual people GLBs behind `club_pit_crew.res` (2.3 MB) and `openrc_fpv5_frame.glb` (1.0 MB). Confirm them with their owners before excluding them.

## Method and limits

- Listed the three ZIPs over HTTP range requests, downloaded the macOS ZIP, extracted its PCK, and read the PCK directory (pack format 4, engine 4.8.0, 4,403 files). Commands are in the [reproduction notes](../../../../research/desktop-installers/README.md).
- Host: Linux, 12 threads, 9 GB RAM. `zstd` 1.5 with `--long=31`.
- The Windows and Linux PCKs were not inventoried separately. Their sizes match the macOS PCK within 3%.
- In the per-group table the two compressed figures for textures agree to 0.1 MB. That fits data that is part flat and part incompressible, but it was not examined further.
- No Inno Setup, MSIX or disk image was built, so installer sizes are estimates from the `zstd` proxy.
- The reason the Corsair schemes are full copies, and whether proofs can become digests, were not investigated in the first study. Those are questions for their owners.
- Web facts come from one reading pass. Unverified items: Store availability in Colombia, Store certification of this game's mixed asset terms, SignPath's view of assets, `Open Anyway` for ad-hoc apps on macOS 26, the itch app's quarantine behaviour, and Inno's maximum dictionary size on the pinned version.

## Sources

[GitHub release limits](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) · [community thread on a 2.8 GB asset](https://github.com/orgs/community/discussions/196657) · [container registry limits](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry) · [SmartScreen reputation](https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation) · [Smart App Control](https://support.microsoft.com/en-us/topic/what-is-smart-app-control-285ea03d-fa88-4d56-882e-6698afdb7003) · [free Store registration](https://learn.microsoft.com/en-us/windows/apps/publish/whats-new-individual-developer) · [Store MSIX requirements](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/app-package-requirements) · [winget submission](https://learn.microsoft.com/en-us/windows/package-manager/package/repository) · [SignPath Foundation terms](https://signpath.org/terms) and [projects](https://signpath.org/projects) · [Apple: open an app from an unknown developer](https://support.apple.com/en-us/102445) · [Apple fee waiver](https://developer.apple.com/support/fee-waiver) · [running un-notarized code, August 2026](https://eclecticlight.co/2026/08/11/how-can-you-run-code-that-hasnt-been-notarised/) · [Homebrew 6.0.0](https://brew.sh/2026/06/11/homebrew-6.0.0/) · [Godot: running on macOS](https://docs.godotengine.org/en/stable/tutorials/export/running_on_macos.html) · [Godot: exporting packs](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html) · [itch.io butler](https://itch.io/docs/butler/pushing.html) · [Warzone 2100 releases](https://github.com/Warzone2100/warzone2100/releases/latest)
