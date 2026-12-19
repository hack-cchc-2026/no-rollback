from __future__ import annotations

import logging
import queue
import threading
from collections.abc import Callable

log = logging.getLogger(__name__)


class EventWorker(threading.Thread):
    """Runs storage tasks in order, outside the inference loop."""

    def __init__(self, max_pending: int = 100) -> None:
        super().__init__(name="events", daemon=True)
        self._tasks: queue.Queue[Callable[[], None] | None] = queue.Queue(max_pending)
        self.failed = 0

    def submit(self, task: Callable[[], None]) -> None:
        try:
            self._tasks.put(task, timeout=1)
        except queue.Full:
            self.failed += 1
            log.error("Event queue is full; event lost")

    def run(self) -> None:
        while (task := self._tasks.get()) is not None:
            try:
                task()
            except Exception:
                self.failed += 1
                log.exception("Event task failed")

    def close(self) -> None:
        self._tasks.put(None)
        self.join(timeout=10)
