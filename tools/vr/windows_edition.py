"""Derive a desktop VR edition in an isolated, imported project copy."""

from configparser import ConfigParser
from contextlib import contextmanager
from io import StringIO
from pathlib import Path


PRODUCT = "OpenRC Simulator VR"
EXE = PRODUCT + ".exe"
FEATURE = "openrc_vr_experimental"
PRESET = "Windows VR Experimental"
LINUX_PRESET = "Linux VR Experimental"
LINUX_EXE = "openrc-simulator-vr.x86_64"


def _preset(text: str, *, linux=False) -> str:
    cfg = ConfigParser(interpolation=None, delimiters=("=",))
    cfg.optionxform = str
    cfg.read_string(text)
    name = "Linux" if linux else "Windows"
    platform = "Linux" if linux else "Windows Desktop"
    names = [s for s in cfg if cfg[s].get("name") == f'"{name}"']
    if len(names) != 1:
        raise ValueError(f"Expected one {name} export preset")
    base = dict(cfg[names[0]])
    options = dict(cfg[names[0] + ".options"])
    if (base["platform"] != f'"{platform}"' or base["custom_features"] != '""'
            or options["binary_format/architecture"] != '"x86_64"'
            or options["binary_format/embed_pck"] != "true"):
        raise ValueError(f"Expected the standard embedded x86_64 {name} preset")
    # Godot MODE_SCRIPT_TEXT keeps the exact bytes hashed by FlightLog.
    preset = LINUX_PRESET if linux else PRESET
    base.update(script_export_mode="0", name=f'"{preset}"', custom_features=f'"{FEATURE}"', export_path='""')
    if not linux:
        options.update({"application/product_name": f'"{PRODUCT}"',
                        "application/file_description": f'"{PRODUCT} Experimental"',
                        "debug/export_console_wrapper": "0"})
    cfg.clear()
    cfg.read_dict({"preset.0": base, "preset.0.options": options})
    output = StringIO()
    cfg.write(output, space_around_delimiters=False)
    return output.getvalue()


def _project(text: str) -> str:
    lines = text.splitlines()
    if any(line.strip().startswith(("[xr]", "config/custom_user_dir_name", "config/use_custom_user_dir",
                                    "rendering_device/driver.windows")) for line in lines):
        raise ValueError("Unexpected existing VR or profile settings")
    # Godot resolves the graphics driver, XR and user directory before loading GDScript.
    # Setup's saved desktop renderer must never override these defaults on the next flight.
    changes = {
        'config/name="OpenRC Simulator"': f'config/name="{PRODUCT}"\nconfig/use_custom_user_dir=true\n'
                                         f'config/custom_user_dir_name="{PRODUCT}"',
        'config/project_settings_override.template="user://renderer.cfg"': "",
        'renderer/rendering_method="gl_compatibility"': 'renderer/rendering_method="mobile"\n'
                                                       'rendering_device/driver.windows="vulkan"',
    }
    for key, value in changes.items():
        if lines.count(key) != 1:
            raise ValueError(f"Unexpected desktop project setting: {key}")
        lines[lines.index(key)] = value
    # A direct launch has no --xr-mode on to enable multiview shader variants.
    lines.extend(("", "[xr]", "openxr/enabled=true", "openxr/startup_alert=false",
                  "openxr/reference_space=1", "shaders/enabled=true"))
    return "\n".join(lines) + "\n"


@contextmanager
def staged(app: Path, *, linux=False):
    """Derive the edition only for export. Leave the source trial and desktop presets intact."""
    if (app.resolve().parent / ".git").exists() or any((app / file).exists() for file in ("override.cfg", "project.binary")):
        raise ValueError("Use a private export copy without override.cfg or project.binary")
    project, presets = app / "project.godot", app / "export_presets.cfg"
    original, config = project.read_bytes(), presets.read_bytes()
    vr = _project(original.decode("utf-8"))
    export = _preset(config.decode("utf-8"), linux=linux)
    try:
        project.write_bytes(vr.encode("utf-8"))
        presets.write_bytes(export.encode("utf-8"))
        yield
    finally:
        project.write_bytes(original)
        presets.write_bytes(config)
