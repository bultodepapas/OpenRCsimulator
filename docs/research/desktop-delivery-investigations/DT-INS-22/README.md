# DT-INS-22 · Mac disk image trial, 20 December 2026

The [candidate builder](../../../../tools/release/README.md#mac-disk-image-candidate) ran on Ángel, Apple M1 arm64, macOS 27.2.1 (26B131), Python 3.12.16. The input was the [v0.6.14 release](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.6.14) from commit `c696911623de948ea9301a68716a851f4684e586`, [run 50562848350](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/50562848350). Use those identities and the published ZIP, manifest and checksum file with the linked recipe. The builder was a local change on `e37a8894f`. The packaged app predates the install-volume startup hint.

| Input or result | SHA-256 |
| --- | --- |
| macOS Universal ZIP, 2,114,969,167 bytes | `a50b5685671ed8d3db64bd73bf97ec5ed2ffeb0c8345d5c2ffc4d387d9f8e687` |
| Builder, macos_dmg.py | `a1151f2645e6d7c9b415fe0bcfaf0b4ed84b24167b30bddb012e6f0b6dbdfa5d` |
| Candidate DMG, 2,117,226,021 bytes | `33990caa676c27ff18d56e2d3007198bd965c76c595ed03a3cc965a98c22f938` |
| Installed reference receipt | `4d9eeb577d8f8af5c01f324466bb676ae162f4a7f339fa40acd73c345ef2763b` |

The initial writable image ran out of space copying the PCK. The image checksum passed but the mounted file comparison caught the truncation. Reserving 512 MiB above the expanded payload fixed the copy. The final compressed image had 30,257,627 bytes of headroom below 2 GiB. This OS warned that several hdiutil operations are deprecated.

- The mounted payload matched the ZIP extraction including executable bits. The Finder metadata placed the folder on the left, Applications on the right and help below. The Applications link resolved to `/Applications`.
- Strict deep codesign verification passed. Local `spctl --assess --type execute` rejected the ad-hoc app with status 3. This build cannot claim trusted distribution.
- Copied the folder with ditto into an isolated Applications directory and ejected the image. The installed signature and arm64 receipt verified. The checked, headless Ugly Stik trace passed 12 ticks at 240 Hz with `gdscript_reference`.

The installed executable recorded a separate calm Ugly Stik flight with `--headless --audio-driver Dummy --quit-after 240 --fixed-fps 60` and user arguments `--quick-flight --aircraft=jensen-das-ugly-stik-60 --weather=calm --flight-log=<new-path>`. The packaged flight-log CLI verified all 957 rows from tick 0 through 956 in exact mode, `complete=true`, `solver_changed=false`. The trace-only route exits before recording.

- Recording SHA-256 was `d3fa2cc84845c5b4160b25b4c86e3b9a479b7db7633a08cc1dd0d47819a32efe`.
- Both arm64 solver identities were `b1a808b400248a9369d7b38a2f13cfefa3bfc19eaf17fbf028302fffc52df420`.

The transfer used curl. No browser quarantine, Finder drag, interactive approval, display, controller, update, offline or Intel claim follows. Keep the [remaining qualification steps](../../../plans/desktop-installers.md#build-and-qualification-order) open.

## Distribution diagnosis

On the same mounted candidate, `codesign -dv --verbose=2` reported an ad-hoc signature and no team identifier. On Ángel, `syspolicy_check distribution "<app path>" --json` returned 70 with an **Adhoc Signed App** warning and a fatal **Notary Ticket Missing** finding. The active keychain search found no valid Developer ID Application signing identity. This result applies to that user session and candidate only. Subsequent builds record the distribution check when available.

[Apple’s distribution requirements](https://developer.apple.com/help/account/certificates/create-developer-id-certificates) apply to direct downloads. A PKG would also need a trusted installer signature. [Official Homebrew casks](https://docs.brew.sh/FAQ.html) require Gatekeeper acceptance. [Steam](https://partner.steamgames.com/doc/store/application/platforms) requires notarization for new Mac apps. [Mac Admins Open Source](https://macadmins.io/project-onboarding/) serves the Mac administration community. No eligibility or sponsorship was established for this simulator.
