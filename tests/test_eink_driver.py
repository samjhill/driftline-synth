"""Waveshare vendor driver import (no hardware required)."""

from __future__ import annotations

import sys
from pathlib import Path
from unittest.mock import Mock, call

ROOT = Path(__file__).resolve().parent.parent
VENDOR = ROOT / "vendor" / "waveshare"


def test_vendor_epd2in13_v4_has_epd_class():
    assert VENDOR.is_dir(), "vendor/waveshare missing — run scripts/ensure_waveshare_vendor.sh"
    vendor_str = str(VENDOR)
    if vendor_str not in sys.path:
        sys.path.insert(0, vendor_str)
    mod = __import__("waveshare_epd.epd2in13_V4", fromlist=["epd2in13_V4"])
    assert hasattr(mod, "EPD")
    assert mod.EPD.__name__ == "EPD"


def test_lgpio_claim_status_is_not_used_as_a_gpio_number(monkeypatch):
    monkeypatch.syspath_prepend(str(VENDOR))
    monkeypatch.delenv("EINK_FORCE_GPIOZERO", raising=False)
    from waveshare_epd import epdconfig

    chip = 7
    lgpio = Mock(SET_PULL_NONE=0)
    lgpio.gpiochip_open.return_value = chip
    lgpio.gpio_claim_output.return_value = 0
    lgpio.gpio_claim_input.return_value = 0
    monkeypatch.setitem(sys.modules, "lgpio", lgpio)
    monkeypatch.setitem(sys.modules, "spidev", Mock())

    panel = epdconfig.RaspberryPi()
    panel.digital_write(panel.PWR_PIN, 1)
    lgpio.gpio_write.assert_called_once_with(chip, 18, 1)
    panel.digital_read(panel.BUSY_PIN)
    lgpio.gpio_read.assert_called_once_with(chip, 24)

    panel.module_exit(cleanup=True)
    assert set(entry.args for entry in lgpio.gpio_free.call_args_list) == {
        (chip, 17), (chip, 18), (chip, 24), (chip, 25)
    }
    lgpio.gpio_claim_output.assert_has_calls(
        [call(chip, pin, level=0, lFlags=0) for pin in (17, 25, 18)]
    )
    lgpio.gpiochip_close.assert_called_once_with(chip)

