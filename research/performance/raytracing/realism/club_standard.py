"""Start only the private Windows desktop diagnostic at normal integrity."""
import os
from pathlib import Path
import sys


def main(args):
    if (not args or not Path(args[0]).is_absolute() or Path(args[0]).suffix.lower() != ".exe"
            or os.environ.get("OPENRC_CLUB_DESKTOP") != "1"
            or os.environ.get("VK_INSTANCE_LAYERS") != "VK_LAYER_OPENRC_club"
            or not os.environ.get("OPENRC_CLUB_VK_LOG") or "--t=15" not in args):
        raise ValueError("Expected a private 15-second Club desktop run")
    # The benchmark checkout can stage this script at its root.
    here = Path(__file__).resolve().parent
    if not (here / "tools").is_dir():
        sys.path.insert(0, str(here.parents[3]))
    from tools.graphics.raytracing.standard_editor import run_standard_user

    return run_standard_user(args)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
