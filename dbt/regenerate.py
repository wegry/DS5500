"""Regenerate every tracked analysis output after a model change.

    uv run python dbt/regenerate.py            # from the DS5500 root

1. `dbt build`: the models, their tests, and the analysis models that write their CSVs
   (leave-one-out validation, matching validation, k sensitivity, and the data behind the
   report figures).
2. The 20-year Monte Carlo, which stays in Python for its sampling: a zero-uncertainty
   check against dbt, then the full run with the settings below.
3. The matching sensitivity (dbt/portfolio_matching_sensitivity.py --with-hvac): the
   feature, HVAC-label, and per-option leave-one-out tables, the decision-level agreement
   table, and the cross-validated distance coefficients.

The submitted reports and presentations (report/, presentation/) read frozen copies of
these outputs in their own data/ folders, so regenerating never changes them.

Stops at the first failing step.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

DBT = Path(__file__).resolve().parent
ROOT = DBT.parent
BIN = Path(sys.executable).parent

# Monte Carlo settings of the tracked outputs (analysis_outputs/monte_carlo_20yr/)
DRAWS, SEED = 5000, 5500
# assumed triangular discount-rate bounds (not sourced probabilities)
OWNER_RATES, SOCIETAL_RATES = ("0.05", "0.09"), ("0.01", "0.03")


def run(label: str, command: list[str], cwd: Path = ROOT) -> None:
    print(f"\n== {label}", flush=True)
    if subprocess.run(command, cwd=cwd).returncode:
        sys.exit(f"Failed: {label}")


def main() -> None:
    argparse.ArgumentParser(description=__doc__.split("\n")[0]).parse_args()

    run("dbt build", [str(BIN / "dbt"), "build"], cwd=DBT)

    py = sys.executable
    run("20-year Monte Carlo check", [py, "dbt/monte_carlo_20year.py", "--zero-uncertainty"])
    run("20-year Monte Carlo",
        [py, "dbt/monte_carlo_20year.py", "--draws", str(DRAWS), "--seed", str(SEED),
         "--owner-rate-range", *OWNER_RATES, "--societal-rate-range", *SOCIETAL_RATES])

    run("Matching sensitivity",
        [py, "dbt/portfolio_matching_sensitivity.py", "--with-hvac", "--seed", str(SEED)])

    print("\nDone. Review the changes with `git diff --stat`.")


if __name__ == "__main__":
    main()
