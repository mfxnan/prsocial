# Reconstruction runner: same entry-point behavior as the original run.py
# (insert this directory into sys.path, import main from pr_social_tui,
# call it under __main__). Reconstructed from static analysis; not run
# against any endpoint during reconstruction.
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from pr_social_tui import main

if __name__ == "__main__":
    main()
