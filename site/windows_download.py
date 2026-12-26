"""Project a verified Windows release onto the static download pages."""
from copy import deepcopy
from pathlib import Path
import re
import sys
import zipfile

SITE = Path(__file__).resolve().parent
REPOSITORY = "bultodepapas/OpenRCsimulator"
RECORD = SITE / "windows-download.json"


def read_release(directory, tag, commit, run_id):
    sys.path.insert(0, str(SITE.parent))
    try:
        from tools.release import manifest
    finally:
        sys.path.pop(0)

    release = manifest.verify(directory, expected_commit=commit, expected_tag=tag,
                              expected_run_id=run_id, expected_repository=REPOSITORY)
    if release["format"] == manifest.FORMAT:
        return None  # v2, ZIPs only
    if release["format"] != manifest.SETUP_FORMAT:
        raise ValueError("Website downloads require a v2 or v3 release")
    portable = release["artifacts"][1]
    setup = release["installers"][0]
    with zipfile.ZipFile(directory / portable["filename"]) as archive:
        payload_bytes = sum(item.file_size for item in archive.infolist())
    return {"tag": tag, "zip_bytes": portable["bytes"], "setup_bytes": setup["bytes"],
            "payload_bytes": payload_bytes}


def megabytes(size):
    if type(size) is not int or size <= 0:
        raise ValueError("Expected positive download or payload size")
    return f"{(size + 999999) // 1000000:,} MB".replace(",", "\u202f")


def render(page, record, copy):
    # The Spanish output is also next run's source. Rebuild optional markup on
    # every pass, including when reverting to a ZIP-only release.
    for element in page.select("[data-setup]"):
        element.decompose()
    intro = page.select_one('[data-i18n="downloadIntro"]')
    intro.attrs.pop("hidden", None)
    if page.select_one(".download-links a[href$='.exe']"):
        raise ValueError("Unexpected manual installer link")
    if record is None:
        return
    tag = record["tag"]
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z]+(?:\.[0-9A-Za-z]+)*)?", tag):
        raise ValueError("Invalid Windows release tag")
    base = f"https://github.com/{REPOSITORY}"
    stem = f"{base}/releases/download/{tag}/openrc-simulator-{tag}-windows-x86_64"
    portable = page.select('.download-links a[href$="-windows-x86_64.zip"]')
    if (len(portable) != 1 or portable[0]["href"] != stem + ".zip"
            or not page.select_one(f'.download-help a[href="{base}/releases/download/{tag}/SHA256SUMS"]')):
        raise ValueError("Windows downloads must match the page's one portable ZIP and checksum release")
    portable = portable[0]
    setup = deepcopy(portable)
    setup["href"] = stem + "-setup.exe"
    setup["data-setup"] = ""
    setup.select_one(".os-symbol").string = "+"
    portable.insert_before(setup)
    for card, label, kind, size in ((setup, copy["setup"], "EXE", record["setup_bytes"]),
                                    (portable, copy["portable"], "ZIP", record["zip_bytes"])):
        caption = page.new_tag("span", attrs={"class": "windows-edition", "data-setup": ""})
        caption.string = label
        card.strong.append(caption)
        card.select_one("strong + span").string = f"x86_64 · {kind} · {megabytes(size)}"
    intro["hidden"] = ""
    instructions = page.new_tag("p", attrs={"class": "download-intro", "data-setup": ""})
    instructions.string = copy["instructions"].format(size=megabytes(record["payload_bytes"])) + " "
    help_link = page.new_tag("a", href=f"{base}/blob/{tag}/docs/FIRST-LAUNCH.md#1-download-and-check")
    help_link.string = copy["verify"] + " ↗"
    instructions.append(help_link)
    intro.insert_before(instructions)
