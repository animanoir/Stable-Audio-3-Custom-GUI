"""Installs and updates the models. The app runs it once per action, from the Models window.

  python downloads.py <root> list            what is installed, from the disk alone
  python downloads.py <root> check           the same, compared with what is published on Hugging Face
  python downloads.py <root> fetch medium    download what that model is missing or has out of date

It answers in JSON lines: models, progress, fetched, error. A file counts as current when its SHA-256
is the published one. Files go to the Hugging Face cache and are linked into optimized/mlx/models/mlx,
as the runtime itself does; earlier versions stay in that cache.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"

ROOT = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(ROOT / "optimized" / "mlx" / "scripts"))
from weights import DIT_BUNDLES, REPO_ID, SCRIPT_DIR, SHARED  # noqa: E402

_wire = os.fdopen(os.dup(1), "w", buffering=1, encoding="utf-8")
os.dup2(2, 1)


def send(event: str, **data) -> None:
    _wire.write(json.dumps({"event": event, **data}) + "\n")


def _base(tuned: str) -> list[tuple[str, str]]:
    """A base model uses the same text encoder and audio codec as the model tuned from it."""
    dit = f"dit_{tuned}-base_f16.npz"
    return [(f"models/mlx/{dit}", f"MLX/{dit}"), *DIT_BUNDLES[tuned][1:]]


# Model -> its files, the model itself first: (path in optimized/mlx, path in the repository).
MODELS = {name: files + SHARED for name, files in DIT_BUNDLES.items()}
MODELS |= {f"{name}-base": _base(name) + SHARED for name in DIT_BUNDLES}

# Megabytes, shown until the first check brings the real sizes.
SIZES = {"dit_medium": 2907, "dit_sm": 919, "same_l": 1704, "same_s_decoder": 218, "same_s_encoder": 215, "t5gemma": 567}


def about(path: str) -> int:
    name = Path(path).name
    return next((mb * 10**6 for start, mb in SIZES.items() if name.startswith(start)), 0)


def local(rel: str) -> Path:
    return SCRIPT_DIR / rel


def digest(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def published() -> tuple[str, dict]:
    """The latest revision, and for each file its size, SHA-256 and date."""
    from huggingface_hub import HfApi

    api = HfApi()
    revision = api.model_info(REPO_ID).sha
    paths = sorted({hf for files in MODELS.values() for _, hf in files})
    info = {}
    for item in api.get_paths_info(REPO_ID, paths, revision=revision, expand=True):
        date = item.last_commit.date.timestamp() if item.last_commit else None
        info[item.path] = {"size": item.size, "sha256": item.lfs.sha256 if item.lfs else None, "date": date}
    return revision, info


def outdated(files: list[tuple[str, str]], info: dict) -> set[str]:
    """The installed files that differ from the published ones. Reads them whole: about 1 s per 3 GB."""
    here = [(rel, hf) for rel, hf in files if local(rel).exists() and info.get(hf, {}).get("sha256")]
    with ThreadPoolExecutor() as pool:
        hashes = list(pool.map(lambda item: digest(local(item[0])), here))
    return {rel for (rel, hf), found in zip(here, hashes, strict=True) if found != info[hf]["sha256"]}


def describe(info: dict | None = None, old: set[str] = frozenset()) -> None:
    models = []
    for name, files in MODELS.items():
        size = {rel: (info or {}).get(hf, {}).get("size") or about(rel) for rel, hf in files}
        missing = [rel for rel, _ in files if not local(rel).exists()]
        models.append({
            "name": name,
            # The encoder only matters for working from sounds, and SAME-L's can stand in for SAME-S's.
            "installed": not [rel for rel in missing if "encoder" not in rel],
            "missing": sum(size[rel] for rel in missing),
            "outdated": sum(size[rel] for rel, _ in files if rel in old),
            "size": sum(size.values()),
            "date": (info or {}).get(files[0][1], {}).get("date"),
        })
    send("models", models=models, checked=time.time() if info else None)


class Progress:
    """Stands in for the progress bar of huggingface_hub and reports to the app instead."""

    done, total, last = 0, 0, 0.0  # over all the files of one fetch

    def __init__(self, *args, total=None, initial=0, **kwargs):
        self.total, self.n, self.moved = total, initial, 0
        self.format_dict = {}

    def report(self) -> None:
        if time.time() - Progress.last > 0.2:
            Progress.last = time.time()
            here = min(max(self.n, self.moved), self.total or sys.maxsize)
            send("progress", done=Progress.done + here, total=Progress.total)

    def update(self, amount=1):
        self.n += amount
        self.report()

    def update_transfer(self, amount):  # bytes received but not yet written
        self.moved += amount
        self.report()

    def __enter__(self):
        return self

    def _nothing(self, *args, **kwargs):
        pass

    __exit__ = close = refresh = set_postfix_str = set_transfer_postfix_str = set_description = _nothing


def link(cached: str, target: Path) -> None:
    """Point the runtime's path at the downloaded file in one step, so it is never missing."""
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() and not target.is_symlink():
        target.rename(target.with_name(f"{target.stem} (replaced {time.strftime('%Y-%m-%d %H.%M.%S')}){target.suffix}"))
    fresh = target.with_name(f".{target.name}.{os.getpid()}")
    fresh.symlink_to(cached)
    os.replace(fresh, target)


def fetch(name: str) -> None:
    from huggingface_hub import hf_hub_download
    from huggingface_hub.constants import HF_HUB_CACHE

    revision, info = published()
    files = MODELS[name]
    old = outdated(files, info)
    wanted = [(rel, hf) for rel, hf in files if rel in old or not local(rel).exists()]
    Progress.total = sum(info[hf]["size"] for _, hf in wanted)
    place = Path(HF_HUB_CACHE)
    place.mkdir(parents=True, exist_ok=True)
    if shutil.disk_usage(place).free < Progress.total + 2 * 10**9:
        raise RuntimeError(f"Not enough free space: this needs {Progress.total / 1e9:.1f} GB, plus 2 GB to spare.")
    send("progress", done=0, total=Progress.total)
    for rel, hf in wanted:
        for again in (False, True):  # a damaged file stays in the cache under its right name
            cached = hf_hub_download(REPO_ID, hf, revision=revision, tqdm_class=Progress, force_download=again)
            if not info[hf]["sha256"] or digest(Path(cached)) == info[hf]["sha256"]:
                break
        else:
            raise RuntimeError(f"{Path(hf).name} arrived damaged twice. Nothing was replaced; try again later.")
        link(cached, local(rel))
        Progress.done += info[hf]["size"]
        send("progress", done=Progress.done, total=Progress.total)
    send("fetched", name=name)
    describe(info)


def main() -> None:
    command, *rest = sys.argv[2:]
    try:
        if command == "list":
            describe()
        elif command == "check":
            _, info = published()
            every = sorted({item for files in MODELS.values() for item in files})
            describe(info, outdated(every, info))
        elif command == "fetch":
            fetch(rest[0])
    except Exception as e:
        import traceback

        traceback.print_exc()
        offline = any(word in type(e).__name__ for word in ("Connect", "Timeout", "Network", "Offline"))
        send("error", message="Hugging Face can't be reached. Check the internet connection." if offline else str(e))


if __name__ == "__main__":
    main()
