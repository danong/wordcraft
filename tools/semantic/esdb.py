"""Read ordinary US and UK words from the pinned English Speller Database."""

from hashlib import sha256
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
from urllib.request import urlopen

RELEASE = "rel-2026.02.25"
ARCHIVE_SHA256 = "74e7cc3e9e03e609c1c74bb7e8862fcd988cdd64768dcbee4611581b7e633852"
URL = f"https://codeload.github.com/en-wl/wordlist/tar.gz/refs/tags/{RELEASE}"
CACHE = Path(__file__).resolve().parents[2] / ".cache" / "esdb"
ORDINARY_WORD = re.compile(r"[a-z]{3,14}")


def source_directory(offline):
    source = CACHE / f"wordlist-{RELEASE}"
    if (source / "scowl.db").is_file():
        return source
    if not (source / "scowl").is_file():
        if offline:
            raise ValueError("ESDB source is not cached. Run make corpus once online.")
        CACHE.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=CACHE) as directory:
            archive = Path(directory) / "esdb.tar.gz"
            with urlopen(URL, timeout=60) as response, archive.open("wb") as output:
                shutil.copyfileobj(response, output)
            if sha256(archive.read_bytes()).hexdigest() != ARCHIVE_SHA256:
                raise ValueError("ESDB source archive checksum mismatch")
            with tarfile.open(archive) as archive_file:
                archive_file.extractall(directory, filter="data")
            (Path(directory) / source.name).rename(source)
    subprocess.run(["make", "scowl.db"], cwd=source, check=True, stdout=subprocess.DEVNULL)
    return source


def load_words(size, offline=False):
    source = source_directory(offline)
    words = set()
    for dialect in ("A", "B"):
        result = subprocess.run(
            ["./scowl", "word-list", str(size), dialect, "1", "--wo-poses", "abbr",
             "--categories=", "--dot", "False"],
            cwd=source, text=True, encoding="utf-8", capture_output=True,
        )
        if result.returncode != 0:
            raise ValueError(f"ESDB extraction failed: {result.stderr.strip()}")
        words.update(word.upper() for word in result.stdout.splitlines() if ORDINARY_WORD.fullmatch(word))
    return words
