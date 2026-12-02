# Licensing foundations: open code, reserved assets and project identity

Research date: **2026-11-30**. This is a research and design proposal, not an adopted license, a signed permission, a legal opinion or a worldwide clearance. The existing [aircraft licensing guide](../AIRCRAFT-LICENSING.md) remains the operating guide. No existing rights or distributed terms are changed by this record.

Implementation followed the owner's subsequent instruction. The current [licensing scope](../../LICENSING.md), [asset register](../../ASSET-LICENSES.md) and [identity policy](../../TRADEMARKS.md) are separate operative documents; the implementation checks below do not establish missing contributor permissions.

## Scope and method

The owner requested twenty investigations using Terra/max helpers. The intended policy is freely reusable simulator code, with separately governed models, artwork and branding. For assets whose owners choose to reserve them, the preferred permission covers official releases; inclusion in forks is optional and requires the relevant owner's permission unless existing rights already allow it. Preserve open third-party resources under their actual terms.

Each investigation has a distinct question, primary sources and an OpenRC application. Helpers are source-read-only, with at most three running concurrently. Invocations explicitly request `gpt-6.1-terra` and `max`; the tool exposes acceptance of those parameters, not independent effective-model telemetry. The lead evaluates the findings and owns this synthesis. An example project's policy is evidence of its practice, not authority to impose the same terms here.

The initial checkout was `main` at `b5fe1b32e44c2470b2e62826118016f62e5b71d1`, with unrelated work in progress. Other work advanced HEAD to `bcb6073dc4b3b3a852112ca441793ab62ede59e6` during research. A comparison of the inspected license, permission, branding and export paths found no committed changes between those snapshots. Sources and release permissions are version-specific; published binaries and private correspondence have not been audited.

All twenty investigations are complete, including an independent challenge of the integrated proposal. Findings below distinguish observed source terms from proposed OpenRC practices. Completion of this research is not a release-clearance or compliance claim.

## OpenRC findings to reconcile

| Evidence inspected | What it establishes | What remains unresolved |
| --- | --- | --- |
| [Root README](../../README.md#license), [license](../../LICENSE) and [aircraft guide](../AIRCRAFT-LICENSING.md#relationship-to-this-repositorys-mit-license) | The project already distinguishes code and asset terms. | Identify the exact covered contributions and their historical notices rather than announcing a blanket new reservation. |
| [Application help](../../app/ui/help_screen.gd) and [export metadata](../../app/export_presets.cfg) | The help text says MIT licence and Windows copyright metadata says MIT License. | Clarify the product's mixed terms without suggesting MIT covers every shipped resource. |
| [Turbo Lumber](../../app/assets/aircraft-notices/turbo-lumber-evolution.txt) and [MoonRunner](../../app/assets/aircraft-notices/moonrunner-x99.txt) notices | Binary and source permission is recorded for `v0.1.9-beta.1`; later releases, modifications and sublicensing are not established there. Both model paths are also present in local tag `v0.3.3`. | Find an applicable superseding grant or agree a lawful future route. Tagged-source presence does not prove the contents of published binaries or the absence of private permission. |
| [F4U manifest](../../assets/aircraft/f4u-corsair-250/source-manifest.json) and [g2.2 delivery notice](../../assets/source-deliveries/f4u-corsair-g2-2/f4u_corsair/g2_2/LICENSE.txt) | The former records an owner distribution decision; the latter reserves author rights and grants no license by delivery. | Reconcile the actual economic-rights owner and downstream terms. Permission to depict an aircraft and permission to reuse its digital files are separate. This research does not reverse the recorded depiction decision or infer the current model's provenance from an older revision. |
| [HX-700 manifest](../../assets/aircraft/hx-700/source-manifest.json), [guide](../AIRCRAFT-LICENSING.md#aircraft-decision-table) and public source tree | Unknown source terms and an uncleared flag coexist with a recorded user-directed beta inclusion. Articulated source bytes are tracked in a later tag. | Establish exact authority, version and use scope; neither a technical flag nor inclusion alone settles the underlying rights. |
| [Partner records](../../site/BRANDS.md) | Permissions differ: FLYWING's summary includes free-project scope, private original files and notice of withdrawal; other partners have different depiction, approval and logo limits. | Check actual agreements before extending channels, fees, brands, editable files or downstream grants. These summaries are not an audit of private correspondence. |
| [OpenRacer notice](../../app/assets/multirotors/openrc-fpv5/NOTICE.md), [tree terms](../../app/assets/landscape/trees/LICENSE.txt), [skin kits](../../tools/skins/README.md) | The content set includes open licenses and editable derived deliveries. | Preserve each applicable license and verify the intended package and source route; a universal official-only art policy would obscure existing rights. |

## Working proposal for review

The proposed arrangement keeps three rights questions separate: permission to reuse software, permission to copy or adapt an asset, and permission to present a product under a particular identity. The owner's preference is an official-release grant for newly reserved assets, with independent fork permissions optional. This preference does not settle the status of historical contributions, third-party resources or lawful exceptions.

| Layer | Proposed treatment | Necessary limit |
| --- | --- | --- |
| Original simulator code and identified covered documentation | Retain standard MIT and its notices. Keep dependency exceptions. | Commercial and closed-source code forks remain possible. |
| Simulation inputs and factual references | Identify the terms for authored files and preserve lawful factual use. | A visual-asset reservation is not a monopoly on aircraft measurements or physical laws. JSON and scripts can contain different kinds of material. |
| Identified newly reserved meshes, rigs, liveries, recordings and artwork | Actual rights holder grants the operator defined official-release permissions; users receive the necessary installation and use rights. | No general grant to independent forks unless the holder chooses it; retain prior and third-party permissions. |
| Existing open resources | Keep each exact license, required source, attribution and change notices. | Do not apply an official-only restriction to CC0, CC BY, CC BY-SA or GPL resources. |
| OpenRC identity and partner marks | Separate artwork terms from trademark/endorsement rules and identify the actual authority. | Preserve truthful reference and applicable legal exceptions; OpenRC cannot grant another owner's rights. |

### Documents and records

Keep the standard [LICENSE](../../LICENSE) unchanged during this research. A later implementation could add a short root scope notice, with a clearly named trademark policy and per-resource terms. Reuse the existing [aircraft permission workflow](../AIRCRAFT-LICENSING.md#permission-request-and-release-record) and [partner summaries](../../site/BRANDS.md); do not create competing permission histories.

Before publishing a newly reserved contribution, make the distinct inbound agreement, public-hosting scope and file-specific terms explicit. Account for GitHub's functional-fork permission and contribution defaults. A later scope clarification cannot resolve a disputed historical grant by assertion.

A rights index should point to authoritative source records and distinguish author, current economic-rights holder and depicted brand owner. Record source and derived hashes, embedded dependencies, the affirmative grant, covered versions, effective term, territory and channels. Track public editable source, GitHub copying, official binaries, paid distribution, modifications, skins, media, mirrors and independent forks separately. Use **allowed / denied / unknown**, with conditions and evidence; unknown is not a verified denial or permission. A hash establishes identity, not title or legal clearance.

An asset may appear in a GLB, a Blender file, a generated script, a website view and an editable skin ZIP. Cover those counterparts explicitly. A new notice should not silently rewrite an immutable delivery or invalidate a generator's provenance hashes. Preserve the original and attach an authorized, versioned supplemental record where appropriate.

### Author permission term sheet

These are negotiation fields, not a ready-to-sign contract:

1. Identify the operator, grantors, coauthors, employer/client authority and third-party components. Identify exact deliverables and revisions. A creator's credit and ownership of the economic rights can belong to different parties.
2. Preserve ownership through a nonexclusive grant where suitable. Specify known copying, conversion, rigging, optimization, adaptation and distribution uses for defined official releases, platforms and channels.
3. State territory, term, consideration, royalties if any, and whether free releases, paid releases and storefronts are covered. Do not infer Steam permission from a free-project approval.
4. Specify what authorized hosts, distributors and end users may do. Decide editable-source publication, Git history and source archives separately from binaries.
5. Agree credit, approved depiction, applicable moral rights, screenshots, trailers and player-created videos, including monetization if intended. Distinguish permission to make a skin from permission to redistribute the underlying model or kit.
6. Leave independent fork and other-product asset permissions with the rights holder unless an existing grant or an express option covers them. Do not restrict the separately licensed code through this field.
7. Define approvals, breach and correction, prospective termination, delisting, already distributed versions, updates and project succession. Any survival or pass-through permission must be agreed rather than invented by a project policy.

### Small implementation sequence

1. Reconcile current rights records against the exact release and source contents. Resolve the beta-only grants and distinguish manufacturer depiction permission from model-file rights. Do not infer permission from a catalog entry or an inclusion decision.
2. Clarify the scope in the README, contributor instructions, application notices, metadata and distributable notices, without changing pre-existing rights. Identify which files the clarification actually covers.
3. Prefer a reviewable build-time content selection/staging step as the first separation candidate. A public build should include a usable reusable visual set and neutral identity; official exports can stage authorized resources through controlled inputs. Runtime optional packs are a later option, not a prerequisite.
4. Verify a clean public checkout can import, build and run without private assets, that official artifacts contain only permitted content, and that notices and matching required source are delivered. Include source archives, skin kits, website assets and target storefronts in that check. These checks have not been run by this research.

Preserve the [simulation and rendering boundaries](../STACK.md#boundaries-and-data-flow), generated pipelines and aircraft bindings. Licensing work should not silently change physics inputs, numerical identities or flight behavior. Retain the current owner instructions and qualified verification routes for any later runtime work.

### Shortcuts to reject

- Changing the code license alone to solve a model or brand permission issue.
- Declaring every resource reserved, or declaring every script MIT, based on file type.
- Treating credits, a delivery, an accessible download, a public GitHub page or a model hash as the missing permission.
- Treating encryption or a PCK as a legal grant or a guarantee against extraction.
- Assuming a new reservation removes previously granted rights or deletes existing public copies.
- Using a blanket noncommercial or no-derivatives label as a substitute for a precise official-release agreement.

## Investigations

### 01. Scope of a mixed software and asset distribution

**Finding:** Licenses apply to identified works. OpenRC's [MIT text](../../LICENSE), [README scope](../../README.md#license) and [existing guide](../AIRCRAFT-LICENSING.md#relationship-to-this-repositorys-mit-license) already distinguish code and resources. Covered software permits commercial reuse and proprietary forks with the required notices. A code license does not establish ownership of every contribution or permission to use a mark as a new product's identity.

**Application:** Keep the standard code license and publish an explicit scope map. Reserved resources need actual owner permissions and useful end-user rights. Offer an independently runnable replacement set; this is proposed engineering, not an existing qualified build route.

Sources: [MIT publisher text](https://opensource.org/license/mit), [OSI explanation of identity](https://opensource.org/faq/#does-open-source-mean-anybody-else-can-use-my-name-and-logo), [REUSE specification](https://reuse.software/spec/), [CC BY 4.0 legal code](https://creativecommons.org/licenses/by/4.0/legalcode.en).

### 02. Doom and Quake: source and original game data

**Finding:** Quake's source README expressly keeps original data under its original terms and describes independently supplied replacement content. Historical shareware and registered editions have different distribution agreements. Doom's README combines a GPL release label with older non-profit wording; that mixed historical text is a reason to identify the controlling edition and documents carefully.

**Application:** Document exactly which components a source recipient must obtain or replace. A source-code release is not a universal grant over its original data. These GPL examples illustrate a boundary; they do not supply an MIT license template or establish present rights in every retail edition.

Sources: [Doom release README](https://github.com/id-Software/DOOM/blob/master/README.TXT), [Quake source README](https://github.com/id-Software/Quake/blob/master/readme.txt), [Quake shareware terms](https://github.com/id-Software/Quake/blob/master/WinQuake/data/SLICNSE.TXT), [registered-game terms](https://github.com/id-Software/Quake/blob/master/WinQuake/data/RLICNSE.TXT).

### 03. Wolfire: commercial code releases with separate artwork

**Finding:** Overgrowth's inspected source release uses Apache-2.0 with exceptions, welcomes mods and commercial conversions using entirely new assets, and requires written permission to redistribute its original assets. Its build guide uses the data from an installed commercial copy. Lugaru is an important counterexample to relying on an old announcement: its 2010 demo-data restrictions differ from the current repository's CC BY-SA asset terms.

**Application:** Distinguish local modification using an authorized installed copy from distributing the underlying art. State permission for each activity and version. Overgrowth does not itself establish an official-build-only rule, and neither example proves OpenRC's chain of title.

Sources: pinned [Overgrowth scope](https://github.com/WolfireGames/overgrowth/blob/245fe4828631c84c0023d29d1525f5716ccb6106/README.md), [build instructions](https://github.com/WolfireGames/overgrowth/blob/245fe4828631c84c0023d29d1525f5716ccb6106/COMPILING.md), [2010 Lugaru announcement](https://www.wolfire.com/blog/2010/05/Lugaru-goes-open-source/), [inspected Lugaru scope](https://github.com/WolfireGames/lugaru/blob/6a58b62858d9c3c3630abf00bf43075f65a09d38/README.md).

### 04. OpenTTD: usable replacement data

**Finding:** OpenTTD separates its GPL engine from selectable graphics and audio data. The installation manual describes obtaining open replacements on first launch or using separately acquired original TTD data. OpenGFX and OpenGFX2 are GPLv2 graphics sets. OpenSFX documents separate licenses for the sound collection, individual inputs and other files.

**Application:** A small reusable aircraft, environment and neutral identity could let contributors run OpenRC without reserved deliveries. Authorized official packs could then be added separately. Missing-pack and offline behavior need a supported route. Access to an original product does not establish unrestricted copying rights.

Sources: pinned [OpenTTD licensing](https://github.com/OpenTTD/OpenTTD/blob/1532de0b803e846b5610aceda9bb10e3e9a78620/README.md#30-licensing), [OpenGFX](https://github.com/OpenTTD/OpenGFX/blob/bdea55136ab72c9acd69c8fc761bd8088398bef1/README.md#50-license), [OpenGFX2](https://github.com/OpenTTD/OpenGFX2/blob/f01f790b8c542dada4702df73692a741f382cb73/LICENSE), [installation manual](https://wiki.openttd.org/en/Manual/Installation), [OpenSFX terms](https://github.com/OpenTTD/OpenSFX/blob/master/README.md#11-license).

### 05. Mozilla: forks and official product identity

**Finding:** Mozilla separates software permissions from branded distribution. Its current policy permits defined unchanged distributions, while modified branded builds need permission. Its trademark guidelines allow truthful references and distinct unbranded projects with the stated conditions. The no-fee condition in its branded-distribution policy is not a restriction in OpenRC's code license.

**Application:** Define official builds, require a distinct identity for unauthorized modified products, preserve truthful attribution and compatibility references, and provide a permission channel. Copyright in logo artwork is a separate question from trademark rights. Actual OpenRC ownership and territorial protection still need evidence.

Sources: [Mozilla distribution policy](https://www.mozilla.org/en-US/foundation/trademarks/distribution-policy/), [trademark guidelines](https://www.mozilla.org/en-US/foundation/trademarks/policy/), [MPL 2.0](https://www.mozilla.org/en-US/MPL/2.0/).

### 06. Godot and Blender: logo artwork is not the whole trademark policy

**Finding:** Godot's press kit puts its logos under CC BY 4.0 while a separate trademark policy controls identity and endorsement uses. Its policy distinguishes a game credit or splash from adopting the mark as another project's identity. Blender's guidelines state that the standalone logo is outside the GPL and describe limited unaltered credit uses; its trademark policy calls for distinct fork branding.

**Application:** OpenRC can choose a simple truthful-reference policy or additionally provide an approved community badge kit. Either requires clear artwork terms, identified authority and separately maintained trademark rules. Do not label all logo artwork proprietary merely because trademark rights are reserved. Blender's direct page fetches returned 403; that portion relied on indexed primary-page excerpts and needs rechecking before adopting detailed wording.

Sources: [Godot press kit](https://godotengine.org/press/), [Godot trademark policy](https://godot.foundation/policies-and-procedures/trademark-policy/), [Blender logo guidelines](https://www.blender.org/about/logo/), [Blender trademark policy](https://www.blender.org/about/trademark-policy/).

### 07. Colombian author rights and the contributor chain

**Finding:** Law 23/1982 article 20 distinguishes human authorship from economic ownership. A written employment or services contract can trigger a limited presumption of economic-rights transfer to the employer or client, unless agreed otherwise. The contributor's name, payment or delivery alone does not establish present licensing authority. Article 183 distinguishes transfers and exclusive arrangements from an ordinary nonexclusive license; do not claim that every nonexclusive permission has a statutory writing requirement. Written evidence is nevertheless the appropriate project practice.

**Application:** Use a grant from the actual rights holder, with term, territory and exploitation modes expressly specified. The inspected article 183 includes five-year and transaction-country defaults when time and territory are omitted. Preserve attribution and other applicable moral rights; agree contemplated optimization and adaptation without a blanket waiver. The cited DNDA AI opinion is nonbinding and distinguishes human creative input from wholly machine-generated output. Obtain local advice on the actual chain and contract.

Sources: [consolidated Law 23](https://normativa.colpensiones.gov.co/colpensiones/compilacion/docs/ley_0023_1982.htm), [DNDA transfer guidance, 2025](https://www.derechodeautor.gov.co/sites/default/files/2025-04/Regimen%20de%20transferencia%2C%20Contrato%20de%20Cesion%20%20Rad.%20126186%20GCAJAVILCA%20Sserna%20Abril%202025.pdf), [Decision 351](https://www.derechodeautor.gov.co/es/decision-andina), [DNDA AI authorship opinion, 2024](https://www.derechodeautor.gov.co/sites/default/files/2024-04/Concepto%20Rad.%2014722%2C%20marzo%202024.pdf). Lead retrieval of some statutory consolidations timed out or returned 403. The accessible DNDA guidance reproduces the amended article 183 on page 3 and discusses the contractual term on page 4; the lead checked those passages directly.

### 08. Andean marks and product appearance

**Finding:** Ownership of a digital file and copyright in a mesh do not settle rights in depicted marks, protected designs or copied artwork. Decision 486 article 157 permits qualified informational uses; its conditions are not a general authorization for branded virtual aircraft. Registered industrial designs have a separate term and scope, with exclusions for certain features dictated entirely by technical considerations or function.

**Application:** Record the basis for a product depiction separately from permission to redistribute its model file. Keep provenance names, assess actual presentation and avoid confusing identity or endorsement. Renaming does not resolve all shape, art or source rights. A register search is territorial and does not clear every unregistered right or another jurisdiction. The cited Andean court discussion is not a simulator-aircraft decision.

Sources: [Decision 351, articles 4–7 and 13](https://www.comunidadandina.org/StaticFiles/201761102019%20en%20Propiedad%20Intelectual.pdf), [Decision 486, articles 113–116, 128–130 and 155–157](https://www.comunidadandina.org/DocOficialesFiles/Gacetas/Gace600.pdf), [Andean court interpretation](https://www.tribunalandino.org.ec/Actos_Aclarados/1_GOAC_5292_Proceso14-IP-2020.pdf), [SIC trademark guidance](https://sedeelectronica.sic.gov.co/sites/default/files/otros/Consejos%20pr%C3%A1cticos%20para%20solicitar%20el%20registro%20de%20una%20marca.pdf).

### 09. Contributor mechanisms that preserve author ownership

**Finding:** A provenance certificate and a license grant serve different purposes. DCO 1.1 certifies the right to submit under an indicated open license and assumes public contribution records; it does not create a tailored reserved-art permission. Harmony and Apache contributor licenses retain ownership but grant broad rights whose sublicensing, patent and recipient scope can exceed this project's needs.

**Application:** Prefer a concise, affirmative, asset-specific nonexclusive permission to the identified operator. Record authority, exact delivery hashes, meshes/rigs/textures, embedded dependencies, adaptation, approved distribution channels and user rights. Make binary, editable-source, public-history, media, paid-release and fork permissions separate decisions. Keep confidential agreements private and publish an authorized scope summary. Templates are examples for counsel, not automatically suitable contracts.

Sources: [DCO 1.1](https://developercertificate.org/), [Harmony individual CLA](https://www.harmonyagreements.org/docs/ha-cla-i-v1.pdf), [Canonical contributor policy](https://canonical.com/legal/contributors), [Apache ICLA](https://www.apache.org/licenses/icla.pdf).

### 10. Previously granted rights and migration

**Finding:** The initial README at `722c50dcb` described the project as MIT while reserving third-party data terms; the current scope is more explicit. That history creates a question for each asset, not proof that everything was validly MIT-licensed. MIT does not expressly use the word irrevocable; treat valid prior grants as surviving a later policy and obtain advice for disputed scope. CC BY 4.0 and GPLv3 expressly describe conditional irrevocability.

**Application:** Either preserve older open resources and add a separately identified reserved pack, or commission independent future replacements. Keep prior notices and authorized historical copies intact. A compatible redistribution or new agreement is different from extinguishing existing recipients' rights. Do not assume every compatible MIT-based licensing change requires fresh consent from every contributor, or that an unauthorized grant clears another party's work.

Sources: [initial README](https://github.com/bultodepapas/OpenRCsimulator/blob/722c50dcbf010057d7879728ed87f4f86d6f9a8e/README.md) as inspected through `git show 722c50dcb:README.md`, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en), [GPLv3 section 2](https://www.gnu.org/licenses/gpl-3.0.en.html), [license compatibility](https://www.gnu.org/licenses/license-compatibility.html).

### 11. Creative Commons resources and bundle boundaries

**Finding:** CC0, CC BY and CC BY-SA permit the relevant commercial reuse with different conditions. ShareAlike applies to shared adaptations; separately bundling an independent work does not automatically change its license. NC selects a kind of use, not approved fork identities. ND distinguishes private adaptations, shared adaptations and technically necessary format changes; it is not a general ban on every edit.

**Application:** Keep the [current tree atlas terms](../../app/assets/landscape/trees/LICENSE.txt) and [oak terms](../../app/assets/landscape/vegetation/LICENSE_OAK.txt). Include creator, source, exact license, supplied notices and changes. Do not append official-build-only restrictions or effective measures that prevent exercise of the granted rights. The oak notice's shorthand about the same license is simplified: CC BY-SA 3.0 section 4(b) also permits specified later licenses with the same elements. The exact adaptation boundary needs factual analysis.

Sources: [CC0 legal code](https://creativecommons.org/publicdomain/zero/1.0/legalcode.en), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en), [CC BY-NC-ND 4.0](https://creativecommons.org/licenses/by-nc-nd/4.0/legalcode.en), [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/legalcode.en). Direct access to the oak publisher was blocked; its indexed page and retained source notices were available.

### 12. GPL models, preferred source and generated artwork

**Finding:** The [OpenRacer notice](../../app/assets/multirotors/openrc-fpv5/NOTICE.md) identifies a GPLv3-derived GLB. Separate independent works can form an aggregate; the model's inclusion does not by itself establish that all simulator code is GPL. Distribution of the covered work requires its own notices and an appropriate corresponding-source route. The [regeneration guide](../../research/drone-racing/DR-29/README.md) is useful evidence, but reproducing a GLB from STL/DXF inputs does not prove that every preferred editable source is available.

**Application:** Check the actual released assets, notices and version-matched source delivery, including the status of the canopy's preferred source. A file extension is not a license boundary: the [logo generator](../../tools/branding/build_logo.py) derives atlas artwork and `.gd` metadata from an SVG. Generator code and copied expressive inputs can have different rights. Independently authored conversion code can keep compatible permissions; the output's terms depend on what it contains.

Sources: [GPLv3 sections 1, 5 and 6](https://www.gnu.org/licenses/gpl-3.0.en.html), [aggregation FAQ](https://www.gnu.org/licenses/gpl-faq.html#MereAggregation), [output FAQ](https://www.gnu.org/licenses/gpl-faq.html#WhatCaseIsOutputGPL), [pinned upstream CAD-source guidance](https://raw.githubusercontent.com/OpenRacer/OpenRacer/15477b200a569dad9d4107e77fdb7cac5acfffd9/cad/Fusion360/README.md). No complete compliance certification was performed. The intake receipt's missing-license statement is stale relative to the current notice and committed GPL text; checkout line endings also change its raw hash.

### 13. GitHub publication, LFS and automatic archives

**Finding:** GitHub's functional public-fork permission is different from a general asset-exploitation license. Its contribution defaults make explicit separate terms important. LFS pointers, source-archive inclusion settings and Git's archive exclusions affect delivery formats; they do not erase clones, existing forks or past grants. Making a repository private does not make its existing public forks private.

**Application:** For future assets whose owners reject functional public copying, use a controlled source supply path. Alternatively, obtain express consent for public hosting and GitHub forks while separately defining broader reuse. Audit tags, source archives, LFS, releases, CI and website outputs. The lead confirmed the articulated HX-700 GLB exists under `assets/aircraft/hx-700/articulated/` in local tag `v4.0.2`; its inclusion in an automatic archive is an inference from the tree and archive rules, not an inspected download. Existing public distribution requires its own assessment.

Sources: [GitHub terms D.5–D.6](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#d-user-generated-content), [source archives](https://docs.github.com/en/repositories/working-with-files/using-files/downloading-source-code-archives#stability-of-source-code-archives), [LFS archive settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/managing-repository-settings/managing-git-lfs-objects-in-archives-of-your-repository#about-git-lfs-objects-in-archives), [repository visibility](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/managing-repository-settings/setting-repository-visibility#making-a-repository-private), [Git archive attributes](https://git-scm.com/docs/git-archive#_attributes).

### 14. Godot: choose content before import and export

**Finding:** The current [startup](../../app/ui/startup.gd) preloads an [intro](../../app/ui/brand_intro.gd) that preloads official artwork and generated metadata. All desktop [export presets](../../app/export_presets.cfg) select resources broadly and include editable skin ZIPs. The [catalog](../../app/app_state/aircraft_catalog.gd) distinguishes physical data from visual families, but builders and generated proofs still constrain replacements.

**Application:** Prefer public/community and authorized official staging before import/export. Supply neutral compatible visuals through the owning pipelines, retain bindings and verify resulting proofs and skin identities. Missing official inputs should fail the official build; public builds should work offline. Runtime PCKs require another integration: namespace resources, select explicitly and avoid uncontrolled replacement. Godot documents preload timing and that directory enumeration does not reflect newly mounted pack contents; the current overlay resolver is not an established general pack loader. Authentication can identify a publisher, but packaging and encryption do not provide permission or assured secrecy.

Sources: [Godot pack workflow](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html), [resource-pack API](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-method-load-resource-pack), [export filters](https://docs.godotengine.org/en/latest/tutorials/export/exporting_projects.html), [encryption-key limitations](https://docs.godotengine.org/en/stable/engine_details/development/compiling/compiling_with_script_encryption_key.html). These documented behaviors still need qualification against the project's pinned engine. No imports, builds or runtime tests were performed.

### 15. REUSE, SPDX and an evidence-backed rights inventory

**Finding:** REUSE supports declarations in headers, sidecars and configuration; SPDX provides standard identifiers and references for custom terms. These improve traceability but do not establish ownership, authenticity of permission or compatibility. A custom identifier must lead to the actual applicable text rather than an unexplained reserved-rights label. Confidential evidence does not justify inventing a public license.

**Application:** Extend existing source records with input/output/embedded relationships and independently scoped permissions. Start with focused changed-file checks and an artifact-to-inventory comparison. Cover source ZIPs, LFS, transformed resources, nested skin kits and website copies. Keep unknown distinct from denied and from a narrow inclusion decision. Introduce a mandatory framework only if its useful coverage justifies the maintenance; metadata lint cannot supply the missing grant.

Sources: [REUSE 3.3](https://reuse.software/spec-3.3/), [SPDX license list](https://spdx.org/licenses/), [SPDX custom license information](https://spdx.github.io/spdx-spec/v2.3.1/other-licensing-information-detected/), [REUSE limits](https://reuse.software/faq/). Local examples: [HX-700 source record](../../assets/aircraft/hx-700/source-manifest.json), [skin index](../../app/assets/skin-kit/models.json), [existing contribution route](../../CONTRIBUTING.md#assets-and-research). No complete inventory or release artifact was validated.

### 16. US and EU vehicle depictions

**Finding:** In AM General v. Activision, a US district court rejected the particular Humvee trademark and trade-dress claims on the facts of a realistic war game. It did not clear all vehicle copyright or foreign design issues. The Supreme Court's later Jack Daniel's decision rejects the special Rogers threshold when a mark identifies the defendant's own goods, without deciding all other expressive-use contexts. Copyright Office useful-article guidance distinguishes utility from separately identifiable artistic expression; it does not clear copied meshes, drawings or artwork.

**Application:** Assess factual reconstruction, source assets, depicted marks and the simulator's own identity separately. Neither a universal renaming rule nor general permission for every airplane follows. Current EU law also needs the correct version: Regulation 2026/715 replaced 6/2002 from 1 July 2026. Article 4 includes physical and nonphysical products but excludes computer programs. Article 20(2)(d) conditions the design-file provision on enabling a covered product to be made; that is neither exclusively physical manufacturing nor proof that every simulator file is covered. Article 21 has qualified reference exceptions. Specific registrations, expiry, acts and territories still require review.

Sources: [filed AM General opinion, document 218](https://cases.justia.com/federal/district-courts/new-york/nysdce/1%3A2017cv08644/483511/218/0.pdf?ts=1585819322), [Jack Daniel's opinion, pages 10 and 20](https://www.supremecourt.gov/opinions/22pdf/22-148_3e04.pdf), [useful articles](https://www.copyright.gov/register/va-useful.html), [EU 2026/715, articles 4 and 19–21, PDF pages 8 and 12–13](https://eur-lex.europa.eu/legal-content/EN/TXT/PDF/?uri=CELEX%3A32026R0715), [2024 reform and application dates](https://eur-lex.europa.eu/eli/reg/2024/2822/oj/eng). The helper read selected full legal passages, not every page; lead direct EUR-Lex retrieval encountered a JS challenge, while official indexed text confirmed the codification and date.

### 17. Steam publishing and promotional rights

**Finding:** Steam's public onboarding requires sufficient authority to publish the product, including a free product. Shipping permissions and store-page screenshots, capsules, trailers and depicted marks are distinct checks. A beta-only or free-project grant does not establish permission for a paid release. The Content Survey addresses shipped AI-assisted content; disclosure does not supply copyright or third-party rights.

**Application:** Identify the publishing entity and negotiate the actual territory, term, channels, distribution and user permissions. Check open-resource notices and required source delivery as well as reserved assets. Evaluate marketing separately from game binaries. The nonpublic Steam Distribution Agreement was not inspected; do not invent its current clauses or claim Valve acceptance. Subscriber terms are not the missing artist-to-publisher grant.

Sources: [Steam onboarding](https://partner.steamgames.com/doc/gettingstarted/onboarding?l=english), [free-to-play distribution](https://partner.steamgames.com/doc/store/freetoplay?l=english), [graphical assets](https://partner.steamgames.com/doc/store/assets/standard?l=english), [Content Survey](https://partner.steamgames.com/doc/gettingstarted/contentsurvey?l=english), [Subscriber Agreement](https://store.steampowered.com/subscriber_agreement/).

### 18. Community media, skins and editable kits

**Finding:** Publisher media policies commonly distinguish permitted gameplay videos and defined advertising revenue from extracted-asset distribution, endorsements and unrelated third-party music or marks. OpenRC's [kits](../../tools/skins/README.md) contain editable `Aircraft.blend` files and paint images. The [image packer](../../tools/skins/pack_image.py) includes all paint images, so an `.orskin` can contain unchanged or derived stock artwork despite not carrying the base mesh. The [player guide](../AIRCRAFT-SKINS.md#authoring-routes-and-quality) promises next-release inclusion without an explicit asset-specific official-use grant.

**Application:** Define local repainting, sharing cleared texture packages, redistributing a base model/kit and submitting work for official inclusion separately. Request an affirmative nonexclusive contribution permission and review submissions instead of promising automatic inclusion. Where rights allow, provide predictable screenshot, streaming and monetized-video permission. Specify the revenue modes covered and retain third-party attribution; a community policy cannot license another owner's music, logo or artwork.

Sources: [Valve video policy](https://store.steampowered.com/video_policy/?l=english), [Minecraft usage guidelines](https://www.minecraft.net/en-us/usage-guidelines), [Xbox game-content rules](https://www.xbox.com/en-US/developers/rules), [Epic fan-content policy](https://legal.epicgames.com/epicgames/fan-art-policy). These examples guide a permission structure; their unrelated restrictions should not be imported into OpenRC's MIT grant.

### 19. Withdrawal, breach and already distributed copies

**Finding:** A reserved-art agreement can choose its term and termination rules. Public-license reinstatement and downstream protections are useful comparisons, not automatic terms of a different agreement. The [FLYWING summary](../../site/BRANDS.md) records a particular 30-day withdrawal condition; that number is not a universal requirement. Harmony's broad permanent grant is another example, not the preferred default for this request.

**Application:** Negotiate either a fixed renewable term or prospective withdrawal, with defined notice, controlled-channel delisting and breach/cure treatment. Expressly decide whether existing users may continue using, reinstalling or re-downloading exact approved builds. Distinguish those cases from distribution to new users. Do not promise removal of copies outside project control or assume survival without agreement. Keep required open-resource source/notice obligations, and require affirmative decisions for paid releases, changed operators and successors. The simpler candidate is prospective delisting plus agreed protection for already received builds.

Sources: [Harmony individual agreement](https://www.harmonyagreements.org/docs/ha-cla-i-v1.pdf), [CC BY 4.0 section 6](https://creativecommons.org/licenses/by/4.0/legalcode.en), [GPLv3 section 8](https://www.gnu.org/licenses/gpl-3.0.en.html). The GNU retrieval for this investigation timed out; official indexed text was checked. No present OpenRC contract or user right is created by this proposal.

### 20. Independent challenge of the integrated arrangement

**Finding:** The independent reviewer found no material new policy error requiring rejection of the research proposal. The inherited uncertainty concerns particular asset grants and historical scope, not a newly established violation. Its primary checks supported the distinctions between public GitHub copying, broader asset rights, prior open grants and the actual economic-rights holder. The reviewer retained the build-time selection proposal as the simpler first implementation candidate.

**Disposition:** Add an explicit before-publication requirement for new reserved contributions and preserve the evidence-based treatment of earlier work. The temporary nineteen-versus-twenty index wording was resolved by integrating this investigation. Keep the standard MIT text, map actual resource terms and test a reusable public content set before considering a runtime pack system. This is a recommendation for implementation and legal review, not an approval gate, a new license or a passed release audit.

Sources rechecked by the reviewer: [GitHub terms D.5–D.6](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#d-user-generated-content), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en), [Colombian Law 23](https://normograma.mintic.gov.co/mintic/compilacion/docs/ley_0023_1982.htm), [MIT text](https://opensource.org/license/mit). Review scope was the integrated candidate, its index and six relevant local files at the recorded second source snapshot; no private agreement, complete history, build or published artifact was cleared.

## Research-stage verification and remaining evidence

At the research stage, the work changed this record and one navigation row in [the research index](README.md). That stage did not edit a license, asset, generated output or runtime source, and did not stage, commit, publish or contact a contributor. Unrelated work was preserved.

The lead checked 41 relative links and heading anchors against committed files plus this new report, confirmed exactly twenty ordered investigation sections, reviewed the integrated text and ran `git diff --check`; the new report also received an explicit whitespace check. These checks returned no errors. The record contains 74 distinct external reference URLs, with retrieval limitations stated in the affected topics. No simulator tests were appropriate to these documentation-only changes. Proposed import, build, release-artifact, device and storefront checks remain unexecuted.

Remaining evidence includes actual contributor/operator identities and grant authority, private agreements, historic contribution-specific scope, the complete content inventory, preferred source for covered copyleft assets, actual release/source/website bytes, working public and official build profiles, and jurisdiction-specific legal review. Primary-page access limitations are stated beside the affected investigations; an indexed excerpt or selected legal passage is not a complete legal audit.

## Subsequent implementation and verification

The implementation preserves the standard MIT text and prior grants, adds the scope/register/identity documents and an unsigned [asset permission template](../ASSET-PERMISSION.md), and updates contributor and player guidance. The desktop exporter now requires readable notices in all three archives, outside the signed Mac application. This checks notice consistency; it does not implement selective public/private content builds or close the asset-rights audit.

Local checks used a dedicated Windows worktree on `F:` at base `0c03e150262edc7651bdb39067a53a2889b2ea6c` with the 56 licensing paths staged there. Concurrent aircraft work in the shared checkout was excluded. Python was 3.12.10; Godot was the pinned `4.8.beta2.official.cafc17a19`. All commands below ran from that candidate root:

| Check | Result and scope |
| --- | --- |
| `python -m unittest discover -s tools/release -p 'test_*.py'` | 120 tests, OK; 32 skipped for unavailable Linux tools or symlink support. Includes original release/publication regressions, hostile ZIP paths, historical compatibility and four portable synthetic handoff tests. |
| `python -m unittest discover -s app/tests -p 'test_export_identity.py'` | 45 tests, OK; 42 Linux-only checks skipped. The three executed receipt tests use fixtures, not actual native builds. |
| `python -m unittest discover -s tools/skins -p 'test_guide_refresh.py'` and `-p 'test_skin_kits.py'` | Three refresh-boundary tests and five existing kit checks passed. |
| `python tools/skins/build_guide.py --check` | Nine complete language sources match the generated standalone guide. |
| Actual-tree notice collection | Seven bundle files, 66 source notices, 227,575 output bytes. The declared source identity was synthetic for this collection probe; no release was finalized. |
| Checked Godot import and `--check-only --script res://ui/help_screen.gd` | Passed with zero errors. Initial import retained eight OBJ/PBR material warnings. |
| Checked `test_ui_help.gd` and `test_ui_language.gd` | Both successful terminal markers observed, zero errors. Includes English/Spanish Help containment at 1080p and all language catalogs. UI flight transitions used the GDScript reference because no native stage library was installed; this is not native-flight or rendered GPU qualification. |
| Bash syntax, changed Python syntax and added Markdown links | Passed. The source MIT blob remains `a8dc52d9fa549ddd0f14b66b79f1f58bccb2c1d6`; Windows checkout line endings do not constitute a license-text change. |

A separate Terra/max reviewer found no remaining material finding after checking the integrated staged delta. Its independent comparison of all ten refreshed kit ZIPs confirmed unchanged hashes, external attributes and timestamps for every non-guide entry; each new guide matches the aircraft-stamped standalone guide. Source delivery notices were preserved.

The actual Linux `zip -r` export path and required CI were not run on this Windows host. Portable archive fixtures do not replace those checks. No release was published, no history was rewritten, and no agreement was accepted on a contributor's behalf. Actual rights-holder agreements, historic scope, complete inventory/source obligations and a qualified public replacement/private staging route remain outstanding.
