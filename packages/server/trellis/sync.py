from __future__ import annotations

import asyncio
import json
import logging
from typing import Any

import websockets
from websockets.asyncio.server import ServerConnection
from web3 import AsyncWeb3, AsyncHTTPProvider
from web3.contract import AsyncContract

from .types import EventHandler

logger = logging.getLogger(__name__)


class SyncServer:
    def __init__(
        self,
        rpc_url: str,
        contract_address: str,
        abi: list[dict],
        events: dict[str, EventHandler] | None = None,
        poll_interval: float = 2.0,
        checkpoint_file: str | None = None,
    ):
        self._w3 = AsyncWeb3(AsyncHTTPProvider(rpc_url))
        self._contract: AsyncContract = self._w3.eth.contract(
            address=self._w3.to_checksum_address(contract_address), abi=abi
        )
        self._events = events or {}
        self._poll_interval = poll_interval
        self._checkpoint_file = checkpoint_file

        self._state: dict[str, Any] = {}
        self._clients: set[ServerConnection] = set()
        self._last_block: int = 0
        self._embedded: list[Any] = []
        self._intent_processor: Any | None = None
        self._running = False

    @property
    def state(self) -> dict[str, Any]:
        return self._state

    @property
    def w3(self) -> AsyncWeb3:
        return self._w3

    @property
    def contract(self) -> AsyncContract:
        return self._contract

    def embed(self, runner: Any) -> None:
        self._embedded.append(runner)

    def set_intent_processor(self, processor: Any) -> None:
        self._intent_processor = processor

    async def _poll_events(self) -> None:
        while self._running:
            try:
                current_block = await self._w3.eth.block_number
                if current_block <= self._last_block:
                    await asyncio.sleep(self._poll_interval)
                    continue

                from_block = self._last_block + 1
                to_block = min(current_block, from_block + 2000)

                for event_name, handler in self._events.items():
                    try:
                        event_filter = getattr(self._contract.events, event_name)
                        logs = await event_filter.get_logs(fromBlock=from_block, toBlock=to_block)
                        for log in logs:
                            handler(dict(log.args), self._state)
                    except Exception as e:
                        logger.error("Error processing event %s: %s", event_name, e)

                self._last_block = to_block
                await self._broadcast_state()
                self._save_checkpoint()

            except Exception as e:
                logger.error("Poll error: %s", e)

            await asyncio.sleep(self._poll_interval)

    async def _broadcast_state(self) -> None:
        if not self._clients:
            return
        msg = json.dumps({"type": "state", "data": self._state}, default=str)
        disconnected = set()
        for ws in self._clients:
            try:
                await ws.send(msg)
            except websockets.ConnectionClosed:
                disconnected.add(ws)
        self._clients -= disconnected

    async def _handle_ws(self, ws: ServerConnection) -> None:
        self._clients.add(ws)
        logger.info("Client connected (%d total)", len(self._clients))
        try:
            snapshot = json.dumps({"type": "snapshot", "data": self._state}, default=str)
            await ws.send(snapshot)

            async for raw in ws:
                try:
                    msg = json.loads(raw)
                    await self._handle_message(ws, msg)
                except json.JSONDecodeError:
                    await ws.send(json.dumps({"type": "error", "error": "invalid JSON"}))
        except websockets.ConnectionClosed:
            pass
        finally:
            self._clients.discard(ws)
            logger.info("Client disconnected (%d remaining)", len(self._clients))

    async def _handle_message(self, ws: ServerConnection, msg: dict) -> None:
        if msg.get("type") == "intent" and self._intent_processor:
            from .types import Intent

            intent = Intent(
                action=msg.get("action", ""),
                params=msg.get("params", {}),
                sender=msg.get("sender"),
            )
            result = await self._intent_processor.process(intent, self._state)
            await ws.send(json.dumps({"type": "intentResult", "data": result.__dict__}, default=str))
        elif msg.get("type") == "subscribe":
            pass
        else:
            await ws.send(json.dumps({"type": "error", "error": "unknown message type"}))

    def _save_checkpoint(self) -> None:
        if not self._checkpoint_file:
            return
        try:
            with open(self._checkpoint_file, "w") as f:
                json.dump({"lastBlock": self._last_block, "state": self._state}, f, default=str)
        except Exception as e:
            logger.error("Checkpoint save failed: %s", e)

    def _load_checkpoint(self) -> None:
        if not self._checkpoint_file:
            return
        try:
            with open(self._checkpoint_file, "r") as f:
                data = json.load(f)
                self._last_block = data.get("lastBlock", 0)
                self._state = data.get("state", {})
                logger.info("Resumed from block %d", self._last_block)
        except FileNotFoundError:
            pass
        except Exception as e:
            logger.error("Checkpoint load failed: %s", e)

    def run(self, host: str = "0.0.0.0", port: int = 8765) -> None:
        asyncio.run(self._run(host, port))

    async def _run(self, host: str, port: int) -> None:
        self._running = True
        self._load_checkpoint()

        if self._last_block == 0:
            self._last_block = await self._w3.eth.block_number

        tasks = [asyncio.create_task(self._poll_events())]

        for embedded in self._embedded:
            if hasattr(embedded, "start"):
                tasks.append(asyncio.create_task(embedded.start(self)))

        async with websockets.serve(self._handle_ws, host, port):
            logger.info("SyncServer running on ws://%s:%d", host, port)
            try:
                await asyncio.gather(*tasks)
            except asyncio.CancelledError:
                pass
            finally:
                self._running = False
