from __future__ import annotations

from collections.abc import AsyncIterator, Callable
from contextlib import asynccontextmanager
from typing import Annotated, Any

from fastapi import Body, FastAPI, HTTPException, Path, Request, Response
from fastapi.responses import HTMLResponse, StreamingResponse
from pydantic import BaseModel, Field

from obravision.config.settings import get_settings

ID_PATTERN = r"^[A-Za-z0-9_-]{1,64}$"
SessionId = Annotated[str, Path(pattern=ID_PATTERN)]


class SessionRequest(BaseModel):
    sessionId: str = Field(pattern=ID_PATTERN)


def _default_engine():
    from obravision.computer_vision.factory import build_engine

    return build_engine(get_settings())


def create_app(engine_factory: Callable[[], Any] = _default_engine) -> FastAPI:
    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        app.state.engine = engine_factory()
        yield
        app.state.engine.stop()

    app = FastAPI(title="ObraVision Vision Worker", version="0.1.0", lifespan=lifespan)

    @app.get("/health")
    def health() -> dict[str, str]:
        return {"service": "vision", "status": "ok"}

    @app.post("/internal/processing/start")
    def start(body: SessionRequest, request: Request) -> dict[str, Any]:
        from obravision.computer_vision.adapters.sources.opencv_source import SourceError
        from obravision.computer_vision.engine import SessionConflict

        engine = request.app.state.engine
        try:
            engine.start(body.sessionId)
        except SessionConflict as exc:
            raise HTTPException(409, str(exc)) from exc
        except SourceError as exc:
            raise HTTPException(503, str(exc)) from exc
        return {
            "sessionId": body.sessionId,
            "stream": {"protocol": "mjpeg", "path": f"/streams/{body.sessionId}/processed"},
        }

    @app.post("/internal/processing/stop")
    def stop(body: SessionRequest, request: Request) -> dict[str, str]:
        if not request.app.state.engine.stop(body.sessionId):
            raise HTTPException(404, "Session is not active")
        return {"sessionId": body.sessionId, "status": "STOPPED"}

    @app.post("/internal/photos/protect")
    def protect_photo(
        body: Annotated[bytes, Body(media_type="image/jpeg")], request: Request
    ) -> Response:
        from obravision.computer_vision.processors.photo_protector import InvalidImage

        try:
            protected = request.app.state.engine.protect_photo(body)
        except InvalidImage as exc:
            raise HTTPException(422, str(exc)) from exc
        return Response(protected, media_type="image/jpeg")

    @app.get("/internal/processing/status")
    def status(request: Request) -> dict[str, Any]:
        return request.app.state.engine.status()

    @app.get("/streams/{session_id}/processed")
    async def processed(session_id: SessionId, request: Request) -> StreamingResponse:
        from obravision.computer_vision.adapters.streaming.mjpeg import MEDIA_TYPE

        streaming = request.app.state.engine.streaming(session_id)
        if streaming is None:
            raise HTTPException(404, "Session is not active")
        return StreamingResponse(
            streaming.stream(), media_type=MEDIA_TYPE, headers={"Cache-Control": "no-store"}
        )

    @app.get("/preview/{session_id}", response_class=HTMLResponse)
    def preview(session_id: SessionId) -> str:
        return (
            "<!doctype html><title>ObraVision</title>"
            '<body style="margin:0;background:#111">'
            f'<img src="/streams/{session_id}/processed" alt="Video procesado" '
            'style="width:100vw;height:100vh;object-fit:contain">'
        )

    return app


app = create_app()
