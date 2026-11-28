"""Build the rank medal atlas from its editable artwork."""
from pathlib import Path
import runpy


if __name__ == "__main__":
    package = Path(__file__).resolve().parents[1] / "art-source" / "pack_medals.py"
    runpy.run_path(str(package), run_name="__main__")
