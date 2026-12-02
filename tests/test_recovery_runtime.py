"""Regressions in the headless FluidSynth installation and MIDI lifecycle."""

from pathlib import Path
from unittest.mock import Mock

import pytest

from config_loader import load_config
from fluidsynth_engine import FluidSynthEngine
from midi_controller import MidiController


def test_recovery_profile_applies_to_services_without_replacing_section_defaults(monkeypatch):
    profile = Path(__file__).resolve().parents[1] / "deploy" / "recovery.yaml"
    monkeypatch.setenv("PI_AMBIENT_CONFIG", str(profile))

    config = load_config()
    assert config["eink"]["enabled"] is False
    assert config["pisugar"]["reseed_on_button"] is True
    assert config["fluidsynth"]["channel"] == 0
    assert config["monitor"]["host"] == "127.0.0.1"


def test_midi_waits_for_keyboard_and_reopens_it_after_unplug(monkeypatch):
    keyboard = "Arturia KeyStep 20:0"
    through = "Midi Through 14:0"
    available = [through]
    first_port, second_port = Mock(), Mock()
    open_input = Mock(side_effect=[first_port, OSError("port disappeared"), second_port])
    monkeypatch.setattr(MidiController, "list_inputs", lambda self: available)
    monkeypatch.setattr("midi_controller.mido.open_input", open_input)
    monkeypatch.setenv("PI_MIDI_MAIN_THREAD", "1")
    midi = MidiController({})

    midi.start(allow_disconnected=True)
    assert not midi.maybe_reconnect_preferred()
    assert not midi.is_listening
    open_input.assert_not_called()

    available.append(keyboard)
    assert midi.maybe_reconnect_preferred()
    assert midi.is_listening
    assert not midi.maybe_reconnect_preferred()

    available.remove(keyboard)
    assert midi.maybe_reconnect_preferred()
    first_port.close.assert_called_once()
    assert midi.port_name is None

    available.append(keyboard)
    assert not midi.maybe_reconnect_preferred()
    assert midi.maybe_reconnect_preferred()
    assert midi.port_name == keyboard
    assert midi.is_listening


def test_fluidsynth_cli_uses_stdin_and_detects_unexpected_exit(tmp_path, monkeypatch):
    soundfont = tmp_path / "test.sf2"
    soundfont.touch()
    proc = Mock()
    proc.poll.side_effect = [None, 1]
    spawn = Mock(return_value=proc)
    monkeypatch.setattr("fluidsynth_engine._HAS_PYFLUIDSYNTH", False)
    monkeypatch.setattr("fluidsynth_engine.shutil.which", lambda _name: "/usr/bin/fluidsynth")
    monkeypatch.setattr("fluidsynth_engine.subprocess.Popen", spawn)
    monkeypatch.setattr("fluidsynth_engine.time.sleep", lambda _seconds: None)

    engine = FluidSynthEngine({"fluidsynth": {"soundfont": str(soundfont)}})
    engine.start()
    assert "-n" in spawn.call_args.args[0]
    assert "-s" not in spawn.call_args.args[0]
    assert "stderr" not in spawn.call_args.kwargs
    engine.silence(0)
    proc.stdin.write.assert_called_once_with("cc 0 120 0\n")
    with pytest.raises(RuntimeError, match="exited with status 1"):
        engine.check_running()
