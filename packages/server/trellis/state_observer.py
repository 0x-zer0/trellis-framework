from __future__ import annotations

import asyncio
import json
import logging
from typing import Any, Callable

import websockets

logger = logging.getLogger(__name__)


class StateObserver:
    def __init__(self, sync_url: str, on_state: Callable[[dict], None] | None = None):
        self._sync_url = sync_url
        self._on_state = on_state
        self._state: dict[str, Any] = {}
        self._connected = asyncio.Event()
        self._running = False

    @property
    def state(self) -> dict[str, Any]:
        return self._state

    async def wait_connected(self) -> None:
        await self._connected.wait()

    async def start(self) -> None:
        self._running = True
        while self._running:
            try:
                async with websockets.connect(self._sync_url) as ws:
                    self._connected.set()
                    logger.info("StateObserver connected to %s", self._sync_url)
                    async for raw in ws:
                        msg = json.loads(raw)
                        if msg["type"] in ("snapshot", "state"):
                            self._state = msg["data"]
                            if self._on_state:
                                self._on_state(self._state)
            except (websockets.ConnectionClosed, ConnectionRefusedError, OSError) as e:
                self._connected.clear()
                logger.warning("StateObserver disconnected: %s, reconnecting in 3s", e)
                await asyncio.sleep(3)

    def stop(self) -> None:
        self._running = False
