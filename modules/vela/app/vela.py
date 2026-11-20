import sys
from pathlib import Path


def run():
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from core.app import main

    return main(sys.argv)


sys.exit(run())
