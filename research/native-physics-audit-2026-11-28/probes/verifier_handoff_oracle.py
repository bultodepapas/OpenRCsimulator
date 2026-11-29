"""Check the published binary64 spheroid candidate with an independent Decimal integral series.

Run next to math_handoff_oracle.py, or pass its path as the only argument.
The 19 points are a defined comparison set. No engine or aircraft is executed.
"""
from contextlib import redirect_stdout
from decimal import Decimal, localcontext
from hashlib import sha256
from io import StringIO
import json
import math
from pathlib import Path
import runpy
import sys


def integral_reference(a, b):
    with localcontext() as ctx:
        ctx.prec = 119
        a, b = Decimal.from_float(a), Decimal.from_float(b)
        x = 1 - (b / a) ** 2
        # Expand the integral of t²/(1-x*t²) from zero to one.
        integral = Decimal(0)
        power = Decimal(1)
        j = 0
        while power > Decimal("1e-115"):
            integral += power / (2 * j + 3)
            power *= x
            j += 1
        alpha = 2 * (1 - x) * integral
        beta = 1 - alpha / 2
        difference = beta - alpha
        rotation = x * x * difference / ((2 - x) * (2 * x - (2 - x) * difference))
        return x, alpha / (2 - alpha), beta / (2 - beta), rotation


def check(candidate_path):
    # The archived candidate publishes a separate closed-log comparison when loaded.
    # Use only its binary64 functions; the reference below uses the integral instead.
    with redirect_stdout(StringIO()):
        functions = runpy.run_path(str(candidate_path))
    root_half = math.sqrt(0.5)
    axes = [(1.0, 1 - 10.0 ** -i) for i in range(2, 16)]
    axes += [(1.5, math.nextafter(1.5, 0.0)), (2.5, 0.48879801151653546)]
    axes += [(1.0, b) for b in (math.nextafter(root_half, 0), root_half, math.nextafter(root_half, 1))]
    translation_errors = []
    rotation_errors = []
    for a, b in axes:
        x, exact_axial, exact_lateral, exact_rotation = integral_reference(a, b)
        d = (a - b) / a
        function = functions["series"] if d * (2 - d) <= 0.5 else functions["legacy"]
        axial, lateral, rotation = function(a, b)
        with localcontext() as ctx:
            ctx.prec = 100
            for observed, exact in ((axial, exact_axial), (lateral, exact_lateral)):
                translation_errors.append(float(abs(Decimal.from_float(observed) - exact)) / math.ulp(float(exact)))
            rotation_errors.append(float(abs(Decimal.from_float(rotation) - exact_rotation) / (x * x)))

    # Exercise a necessary-geometry / numerical-admission counterexample separately.
    a, b = 1.0, 2.0 ** -28
    rounded_e = math.sqrt(1 - b * b / (a * a))
    try:
        elongated = functions["legacy"](a, b)
        elongated_outcome = "finite" if all(math.isfinite(v) for v in elongated) else "nonfinite"
    except ArithmeticError as error:
        elongated_outcome = type(error).__name__
    return {
        "candidate_sha256": sha256(candidate_path.read_bytes()).hexdigest(),
        "axes_tested": len(axes),
        "reference_precision_decimal_digits": 119,
        "max_translational_output_ulp_error": max(translation_errors),
        "max_oracle_scaled_rotational_abs_error": max(rotation_errors),
        "elongated_separate_control": {"axes": [a, b], "rounded_e": rounded_e, "outcome": elongated_outcome},
        "engine_assertions": 0,
    }


if __name__ == "__main__":
    candidate = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).with_name("math_handoff_oracle.py")
    print(json.dumps(check(candidate), indent=2))
