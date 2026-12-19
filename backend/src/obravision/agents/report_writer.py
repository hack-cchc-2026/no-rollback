from __future__ import annotations

import json
from typing import Any

import anthropic
from pydantic import BaseModel, Field

from obravision.config.settings import get_settings

PROMPT_VERSION = "1"
ATTEMPTS = 2
TIMEOUT_S = 120.0

SYSTEM = """\
Redactas en español el borrador del informe de una inspección de seguridad en obra. Un supervisor lo corregirá y
aprobará.

Recibes un JSON con los datos de la inspección. Las incidencias las detectó un sistema de visión artificial, que puede
equivocarse: son posibles faltas, no infracciones comprobadas.

- Usa solo los datos recibidos. No inventes personas, causas, lugares, normas ni cifras.
- Escribe un hallazgo por cada incidencia, con su "ref" exacta y en el mismo orden.
- En las incidencias con review "PENDING" indica que falta la revisión del supervisor. Las "CONFIRMED" ya las confirmó.
- "trackId" es un seguimiento temporal: no identifica a una persona ni sirve para contar personas.
- En "ppeTime", "unknownMs" es tiempo sin evidencia y nunca cuenta como cumplimiento.
- No propongas sanciones ni afirmes que la obra cumple la normativa, tampoco si no hay incidencias.
- Expresa los tiempos como minutos y segundos desde el inicio. Usa frases breves y concretas.
- El resumen tiene entre dos y cuatro frases. La recomendación es una acción preventiva concreta."""


class DraftItem(BaseModel):
    incident_ref: str = Field(description="The ref of the incident, exactly as received.")
    description: str
    recommendation: str


class ReportDraft(BaseModel):
    title: str
    summary: str
    items: list[DraftItem]


class ReportWriterError(RuntimeError):
    """The message is safe to show to the user."""


class ClaudeReportWriter:
    def __init__(self, model: str) -> None:
        self.provider = model

    def write(self, data: dict[str, Any]) -> ReportDraft:
        refs = [incident["ref"] for incident in data["incidents"]]
        for _ in range(ATTEMPTS):
            draft = self._request(data)
            # Every incident appears exactly once and none is invented.
            if draft is not None and sorted(item.incident_ref for item in draft.items) == sorted(refs):
                return draft
        raise ReportWriterError("El borrador generado no coincide con las incidencias")

    def _request(self, data: dict[str, Any]) -> ReportDraft | None:
        key = get_settings().anthropic_api_key
        try:
            client = anthropic.Anthropic(api_key=key.get_secret_value() if key else None, timeout=TIMEOUT_S)
            response = client.messages.parse(
                model=self.provider,
                max_tokens=16000,
                system=SYSTEM,
                messages=[{"role": "user", "content": json.dumps(data, ensure_ascii=False)}],
                output_format=ReportDraft,
                output_config={"effort": "medium"},
            )
        except TypeError as exc:
            # The SDK raises this when it finds no credentials.
            raise ReportWriterError("Falta configurar la clave de la API de Claude") from exc
        except anthropic.AuthenticationError as exc:
            raise ReportWriterError("La clave de la API de Claude no es válida") from exc
        except anthropic.RateLimitError as exc:
            raise ReportWriterError("Se alcanzó el límite de uso de la API de Claude") from exc
        except anthropic.APIStatusError as exc:
            raise ReportWriterError(f"La API de Claude respondió con error {exc.status_code}") from exc
        except anthropic.APIConnectionError as exc:
            raise ReportWriterError("No hay conexión con la API de Claude") from exc
        if response.stop_reason == "refusal":
            raise ReportWriterError("La API de Claude rechazó la solicitud")
        return response.parsed_output


def get_report_writer() -> ClaudeReportWriter:
    return ClaudeReportWriter(get_settings().report_model)
