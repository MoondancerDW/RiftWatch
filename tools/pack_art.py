"""Build the game's art from the editable, self-contained art-source folder."""
from pathlib import Path
import runpy


if __name__ == "__main__":
    package = Path(__file__).resolve().parents[1] / "art-source" / "pack_art.py"
    runpy.run_path(str(package), run_name="__main__")
