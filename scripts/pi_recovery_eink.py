#!/usr/bin/env python3
"""Display the current recovery patch on the Waveshare 2.13-inch V4 panel."""

from __future__ import annotations

import argparse
import logging
import signal
import sys
import threading
import time
from pathlib import Path

from PIL import ImageOps

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "src"), str(ROOT / "vendor" / "waveshare")]

from config_loader import load_config, resolve_data_path
from eink_lock import eink_exclusive_lock
from eink_status import write_eink_status
from patch_resolve import resolve_current_patch
from state_store import StateStore
from status_display import StatusDisplay

log = logging.getLogger("recovery-eink")


def wait_for_busy_assertion(read_busy, timeout: float = 1.0) -> None:
    """Require an actual response from the panel after issuing a refresh."""
    deadline = time.monotonic() + timeout
    while not read_busy():
        if time.monotonic() >= deadline:
            raise TimeoutError("panel did not assert BUSY on BCM24 after a V4 refresh")
        time.sleep(0.01)


def display_frame(frame) -> None:
    from waveshare_epd import epd2in13_V4, epdconfig

    class CheckedPanel(epd2in13_V4.EPD):
        def TurnOnDisplay(self):
            self.send_command(0x22)
            self.send_data(0xF7)
            self.send_command(0x20)
            wait_for_busy_assertion(lambda: epdconfig.digital_read(self.busy_pin))
            self.ReadBusy()

    with eink_exclusive_lock(timeout_seconds=0):
        epd = CheckedPanel()
        try:
            if epd.init() != 0:
                raise RuntimeError("Waveshare V4 initialization failed")
            epd.display(epd.getbuffer(frame))
            epd.sleep()
        finally:
            epdconfig.release_implementation()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path, help="save the current frame without driving GPIO")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    config = load_config()
    app = config.get("app", {})
    store = StateStore(
        resolve_data_path(app.get("state_path", "./state/current_patch.json")),
        resolve_data_path(app.get("favorites_path", "./state/favorites.json")),
    )
    renderer = StatusDisplay({"eink": {"width": 250, "height": 122}})
    stop = threading.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.set())

    previous = None
    while not stop.is_set():
        try:
            patch = resolve_current_patch(config, store)
            if patch != previous:
                frame = ImageOps.mirror(ImageOps.flip(
                    renderer.render("playing", patch.name, patch.scale_name, f"Seed {patch.seed}")
                ))
                if args.preview:
                    frame.save(args.preview)
                    return 0
                display_frame(frame)
                write_eink_status("OK", patch_summary=patch.summary())
                log.info("Displayed patch seed=%s: %s", patch.seed, patch.name)
                previous = patch
        except Exception as exc:
            write_eink_status("ERROR", detail=str(exc))
            log.exception("Display update failed")
            return 1
        stop.wait(2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
