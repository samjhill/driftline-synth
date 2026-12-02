"""Load YAML configuration."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

import yaml


def install_root() -> Path:
    return Path(__file__).resolve().parent.parent


def resolve_data_path(path: str | Path, root: Path | None = None) -> Path:
    """Resolve app-relative paths (e.g. ./state) under the install tree."""
    p = Path(path)
    if p.is_absolute():
        return p
    base = root or install_root()
    return (base / p).resolve()


def load_config(path: Path | None = None) -> dict[str, Any]:
    default_path = install_root() / "config" / "default.yaml"
    with (path or default_path).open() as f:
        config = yaml.safe_load(f)
    overlay_path = os.environ.get("PI_AMBIENT_CONFIG")
    if path is None and overlay_path:
        with Path(overlay_path).open() as f:
            overlay = yaml.safe_load(f) or {}
        for section, settings in overlay.items():
            config.setdefault(section, {}).update(settings)
    return config
