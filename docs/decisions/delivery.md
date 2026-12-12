# Release and repository artifacts

Scope: consequential choices and trade-offs for release and repository artifacts. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Qualify exported artifacts separately from their source tree

**DT / PT1.** Desktop ZIP exports carry one build identity and their actual resources; package inspection, native launch, signing trust and sustained hardware performance are separate checks. Updating remains manual, and installer/web/mobile expansion is not implied by available export templates. Promote the verified artifact bytes rather than rebuilding an assumed equivalent after acceptance. [Delivery contract](../DESKTOP-DELIVERY-PLAN.md#current-delivery), [DT-00-R2](../research/desktop-delivery-investigations/DT-00-R2/README.md).

**DT-MAC-02h.** Bind the final Mac executable, separate PCK and bundle files through a sibling receipt inside the Mac ZIP, independent of Linux native-solver admission. Keeping the receipt outside the signed app avoids post-signing mutation and circular self-hashes. Manifest v2 binds its digests while retaining the six-file public release set; current publication requires v2, and historical v1 verification remains integrity-only. Artifact consistency does not establish publisher trust. Downloaded/quarantined installation must verify sibling access before this becomes a qualified delivery route. [Release contract](../../tools/release/README.md#mac-reference-bundle-identity-dt-mac-02h), [native evidence and remaining gates](../research/desktop-delivery-investigations/DT-MAC-02/README.md).

**DT-LNX-00 planning direction; initial export hardening implemented.** The [Linux plan](../plans/linux-support-distribution.md) preserves one qualified payload per architecture/build environment across project package wrappers; byte-changing transformations precede receipt finalization and exact-artifact qualification. Source-built Flatpak output receives independent receipts and evidence. Managed channels own their updates; portable formats retain explicit replacement. This avoids invalidating native admission or mixing package-manager ownership. [DT-LNX-02a/b](../research/desktop-delivery-investigations/DT-LNX-02/README.md) implements isolated export outputs, exact CI package selection and installed-template verification. Broader distro/ARM64 and Flathub claims remain conditional on the [dated audit's gates](../research/desktop-delivery-investigations/DT-LNX-00/README.md), not on format availability.

## Separate installation ownership from release discovery

**DT-09 / DT-UPD-01 · proposal for qualification.** Retain one portable ZIP per platform and test opt-in managed installation of the same game files. Only an explicitly managed installation with independent recovery may qualify for automatic replacement. Unknown folders stay player-owned. An external package manager owns its own updates. The in-game notice alone cannot authorize installation. The [Linux interruption experiment](../research/desktop-delivery-investigations/DT-UPD-01/updates.md#linux-interruption-experiment) demonstrates a launch gap between two directory moves. Revisit the adapter choice if a maintained framework passes the [same direct-launch, profile and recovery gates](../plans/desktop-installation/plan.md#delivery-sequence) with less project code.

## Keep release numbers in the 0.x series

**Owner decision 2026-12-04.** The 28 November switch from 0.4 to 4.0 was a numbering mistake. The next release is v0.5.0 and follows v4.0.2. The publication plan calls for retiring v4.0.2 from the releases page while preserving tags v4.0.0 to v4.0.2. The release tools have no monotonic-version rule. The in-app update check ranks releases by SemVer. While v4.0.2 remains public, older clients rank it above v0.5.0 and v0.5.0 clients can be offered v4.0.2. Players on v4.0.2 update manually until a release above that number is available. Revisit this policy with the next major number.

## Preserve Git history and limit future artifact growth

The adopted repository policy retains history rather than rewriting active clones or migrating existing evidence to LFS. Full history supports build identity; re-encoding tracked evidence would retain its old blobs and can destroy pixel-level proof. Bound new artifacts with the [large-file check](../../tools/repo/check_large_files.py) and [evidence conventions](../DOCUMENTATION.md#evidence-and-link-checks). Historical disk totals and provider quotas are not ongoing design assumptions. Reopen only with an explicit repository migration requirement and a coordinated plan.

## Separate software, resource and identity permissions

**DX / DT.** Retain MIT for covered software, with explicit [resource scope](../../LICENSING.md), [asset records](../../ASSET-LICENSES.md) and [identity rules](../../TRADEMARKS.md). For newly reserved contributions, obtain a nonexclusive official-release grant from the actual holder; independent asset reuse is optional and separately authorized. Existing open licenses and valid prior grants remain effective. A global code-license change would not resolve the distinct asset and brand permissions.

Preserve original deliveries and historical releases. Readable release notices identify the mixed terms without claiming complete rights clearance. A future source-private content route should start with build-time selection and a usable public replacement before adding a runtime pack system. That architecture still requires implementation and qualification once its asset inputs are authorized. [Research and independent challenge](../research/licensing-foundations-2026-11-30.md), [permission record](../ASSET-PERMISSION.md).
