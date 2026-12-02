# Fresh install for the headless synth

The recovery install boots into FluidSynth with a USB MIDI keyboard. A PiSugar single tap requests a new patch once Power Manager is installed. E-ink and the web monitor are off by default.

## Install on the Pi

1. Flash Raspberry Pi OS Lite with Raspberry Pi Imager. Set your own username and enable SSH for setup. Connect the KeyStep with a data cable and connect headphones or speakers to the Pi's audio output.
2. Boot and SSH in as the account you created. Install Git if needed, then get the project and run the recovery installer from that account.

   ```bash
   sudo apt-get update
   sudo apt-get install -y git
   git clone https://github.com/samjhill/driftline-synth.git ~/pi-ambient-synth
   cd ~/pi-ambient-synth
   ./scripts/install_recovery_mode.sh
   ```

3. Install and register the PiSugar button if you have that board. Select the model printed on your board when the package asks.

   ```bash
   ./scripts/install_pisugar_server.sh
   ./scripts/setup_recovery_pisugar_button.sh
   ```

4. Reboot, reconnect over SSH, and run the checks.

   ```bash
   cd ~/pi-ambient-synth
   ./scripts/recovery_validation.sh
   ```

   Use `./scripts/recovery_validation.sh --without-pisugar` for a keyboard-only build. `RECOVERY_CHECKS_OK` confirms that the live service started FluidSynth, opened a MIDI input, and registered the button when required.

## Verify the instrument by ear

1. Cold boot with the KeyStep connected and play a few notes.
2. Unplug USB while holding a note. The sound should stop. Reconnect, wait a second, and play again.
3. Tap the PiSugar button once and play again. Try a few taps if two patches happen to use the same GM instrument.
4. Boot with the KeyStep disconnected. Connect it and play without restarting the service.

The audio service starts automatically. In normal use you can power on and go straight to the keyboard.

## Troubleshooting

- **No audio.** Run `aplay -l` and check `journalctl -u pi-ambient-synth-midi -b --no-pager`. The recovery profile uses `plughw:CARD=Headphones,DEV=0` for built-in analog audio. For a USB interface or a Pi without an analog jack, set `fluidsynth.alsa_device` in `/etc/pi-ambient-synth/recovery.yaml` to the ALSA card and device shown by `aplay -l`. Restart with `./scripts/start_recovery_synth.sh`.
- **Keyboard missing.** Check the USB data cable and run `./scripts/list_midi_devices.py` with the project venv active. Watch the bridge log with `journalctl -u pi-ambient-synth-midi -f`.
- **PiSugar button missing.** Check `systemctl status pisugar-server` and the selected board model. Re-run `./scripts/setup_recovery_pisugar_button.sh` after changing the Power Manager configuration.

## Optional additions

Re-run the installer with `--with-monitor` to enable the monitor on the Pi's loopback interface. Forward the port with `ssh -L 8080:127.0.0.1:8080 <user>@<pi-host>` and open `http://127.0.0.1:8080/` on your computer.

Once the instrument passes the hardware checks, power the Pi down and fit the Waveshare 2.13-inch black-and-white V4 HAT. Boot the Pi and run `sudo ./scripts/enable_recovery_eink.sh`. If SPI needs a reboot, run the same command again after boot. The display service starts at boot once the first refresh succeeds and updates the patch name and scale on reseed.

Run `./scripts/validate_recovery_eink.sh` to verify the panel responded to a refresh in the current service run. Use `sudo systemctl disable --now pi-ambient-synth-eink` to turn off display updates while keeping the synth playing.

The installer can be re-run from the same checkout. It refreshes the recovery services and preserves local settings in `/etc/pi-ambient-synth/recovery.yaml`.
