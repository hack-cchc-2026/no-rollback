from __future__ import annotations

import logging
import subprocess
import tempfile
from pathlib import Path

from obravision.config.settings import BACKEND_ROOT, get_settings

log = logging.getLogger(__name__)

LANGUAGE = "es"
VAD_MODEL = BACKEND_ROOT / "models/ggml-silero-v6.2.0.bin"
CONVERT_TIMEOUT_S = 120
TRANSCRIBE_TIMEOUT_S = 900


class TranscriptionError(RuntimeError):
    """The message is shown to the user."""


class WhisperTranscriber:
    """Runs whisper.cpp on this machine; the audio never leaves it."""

    language = LANGUAGE

    def __init__(self, model: Path) -> None:
        self._model = model
        self.provider = f"whisper.cpp:{model.stem}"[:64]

    def transcribe(self, audio: Path) -> str:
        """Return an empty string when nobody speaks."""
        if not self._model.is_file() or not VAD_MODEL.is_file():
            raise TranscriptionError("Faltan los modelos de Whisper en el servidor")
        with tempfile.TemporaryDirectory() as folder:
            wav = Path(folder) / "audio.wav"
            _run(
                ["ffmpeg", "-v", "error", "-i", str(audio), "-vn", "-ac", "1", "-ar", "16000", str(wav)],
                CONVERT_TIMEOUT_S,
            )
            # Voice detection stops Whisper from inventing text in silence, and -mc 0 from repeating itself.
            output = _run(
                ["whisper-cli", "-m", str(self._model), "-l", LANGUAGE, "-mc", "0", "-nt", "-np"]
                + ["--vad", "-vm", str(VAD_MODEL), "-f", str(wav)],
                TRANSCRIBE_TIMEOUT_S,
            )
        return " ".join(output.split())


def _run(command: list[str], timeout: float) -> str:
    try:
        result = subprocess.run(command, capture_output=True, timeout=timeout, stdin=subprocess.DEVNULL)
    except FileNotFoundError as exc:
        raise TranscriptionError(f"Falta instalar {command[0]} en el servidor") from exc
    except subprocess.TimeoutExpired as exc:
        raise TranscriptionError("La transcripción tardó demasiado") from exc
    if result.returncode != 0:
        log.error("%s failed: %s", command[0], result.stderr.decode(errors="replace")[-500:])
        raise TranscriptionError("No se pudo transcribir el audio")
    return result.stdout.decode(errors="replace")


def get_transcriber() -> WhisperTranscriber:
    return WhisperTranscriber(BACKEND_ROOT / get_settings().whisper_model)
