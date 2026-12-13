"""V1d display sequence comparison. Verify compiled shader support separately."""
import argparse
import hashlib
from importlib.metadata import version
from io import BytesIO
import json
from pathlib import Path

# Native pixels. Keep temporal filters from carrying information across the cut.
CROP = (640, 360, 1280, 720)
SEGMENTS = {"pilot": range(60), "chase": range(60, 121)}


def validate(reports):
    if len(reports) != 3:
        raise ValueError("Expected three flight reports")
    reference = reports[0]
    for index, report in enumerate(reports):
        preset = "balanced" if index else "combined"
        rays = [4, 3, 1] if index else [16, 4, 1]
        if (report.get("field_budget", "") != "" or report.get("hit_data_requested", False) is not False
                or report["quad_azimuth_requested"] is not (index == 2) or not report["msaa4"]
                or report["scale_3d"] != 1 or not report["seed"] or report["seed"] != reference["seed"]):
            raise ValueError("Expected fixed MSAA, scale and seed with rotation requested only in the last arm")
        args = [a for a in report["arguments"] if not a.startswith("--out=")]
        name = "--rt_realism=" + preset
        if (args.count(name) != 1 or "--rt_quality=high" not in args or "--rt=full" not in args
                or [a for a in args if a.startswith("--rt")] != ["--rt_quality=high", "--rt=full", name]):
            raise ValueError("Expected the unmodified High or balanced sequence")
        args.remove(name)
        if index == 0:
            common = args
        if (not report["sequence"] or not report["full"] or report["cut"] != "chase"
                or report["matched"] != 481 or report["rate"] != 240 or report["step_ticks"] != 4
                or len(report["samples"]) != 121 or report["frames"] != 121 or args != common
                or any(not report[k] or report[k] != reference[k]
                       for k in ("backend", "device", "source_sha256", "engine_sha256"))):
            raise ValueError("Expected the same complete 60 Hz replay")
        for i, row in enumerate(report["samples"]):
            base = reference["samples"][i]
            if (row["tick"] != 4 * i or row["view"] != ("pilot" if i < 60 else "chase")
                    or row["rays"] != rays or row["flags"] != 3389128 or row["lit"] <= 0
                    or any(row[k] != base[k] for k in ("transform", "fov", "state", "lit", "baked"))):
                raise ValueError(f"Pose or lighting mismatch at frame {i}")

    if all(a["sha256"] == b["sha256"] for a, b in zip(reports[1]["samples"], reports[2]["samples"])):
        raise ValueError("Identical balanced sequences cannot demonstrate a sampling change")


def frame(folder, report, i):
    from PIL import Image

    data = (folder / f"{4 * i}.png").read_bytes()
    if hashlib.sha256(data).hexdigest() != report["samples"][i]["sha256"]:
        raise ValueError(f"PNG mismatch at frame {i}")
    with Image.open(BytesIO(data)) as image:
        if image.size != (1920, 1080) or image.mode not in ("RGB", "RGBA"):
            raise ValueError(f"Expected 1080p RGB at frame {i}")
        return image.convert("RGB")


def images(folder, report, frames):
    import numpy as np

    return np.stack([np.asarray(frame(folder, report, i).crop(CROP)) for i in frames])


def cut_frames(paths, reports):
    """Measure the entire display on each side of the cut without filtering across it."""
    import numpy as np

    result = []
    for i in (59, 60, 61):
        row = {"tick": i * 4}
        target = np.asarray(frame(paths[0], reports[0], i), dtype=np.int16)
        for k, label in enumerate(("original", "rotated"), 1):
            trial = np.asarray(frame(paths[k], reports[k], i), dtype=np.int16)
            error = np.abs(trial - target).max(axis=2)
            row[label] = {"mean_max_channel": float(error.mean()), "max": int(error.max()),
                          "over_32": int(np.count_nonzero(error > 32)),
                          "over_32_upper_left_800x460": int(np.count_nonzero(error[:460, :800] > 32)),
                          "over_32_lower_center": int(np.count_nonzero(error[540:730, 750:1170] > 32))}
        result.append(row)
    return result


def compare(paths):
    import torch
    import pycvvdp

    if version("cvvdp") != "0.5.7":
        raise ValueError("Use cvvdp 0.5.7")
    if len({p.resolve() for p in paths}) != 3:
        raise ValueError("Expected separate runs")
    reports = [json.loads((p / "result.json").read_text()) for p in paths]
    validate(reports)
    result = {"seed": reports[0]["seed"], "quad_azimuth_requested": [r["quad_azimuth_requested"] for r in reports],
              "cvvdp": version("cvvdp"), "torch": torch.__version__, "crop_ltrb": CROP, "fps": 60,
              "source_sha256": reports[0]["source_sha256"], "engine_sha256": reports[0]["engine_sha256"],
              "report_sha256": [hashlib.sha256((p / "result.json").read_bytes()).hexdigest() for p in paths]}
    result["cut"] = cut_frames(paths, reports)
    metric = pycvvdp.cvvdp(display_geometry=pycvvdp.vvdp_display_geometry((640, 360), ppd=60),
                          display_photometry=pycvvdp.vvdp_display_photo_eotf(100, contrast=1000),
                          device=torch.device("cpu"))
    result["display"] = metric.get_info_string().strip('"')
    with torch.inference_mode():
        for view, frames in SEGMENTS.items():
            target = images(paths[0], reports[0], frames)
            result[view] = {}
            for i, label in enumerate(("original", "rotated"), 1):
                trial = images(paths[i], reports[i], frames)
                score, stats = metric.predict(trial, target, dim_order="FHWC", frames_per_second=60)
                channels = torch.as_tensor(stats["Q_per_ch"])
                # Rank individual frames with the clip's existing temporal responses.
                worst = min(range(len(frames)), key=lambda j: float(
                    metric.do_pooling_and_jods(channels[:, :, j:j + 1, :])))
                result[view][label] = {"jod": float(score), "worst_tick": frames[worst] * 4}
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs=3, type=Path, help="Combined High, original balanced, rotated balanced")
    print(json.dumps(compare(parser.parse_args().paths), indent=2, allow_nan=False))
