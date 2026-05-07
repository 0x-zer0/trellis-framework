from __future__ import annotations

import logging
from typing import Any

from .tx_sender import TxSender
from .types import Intent, IntentResult, IntentHandler

logger = logging.getLogger(__name__)


class IntentProcessor:
    def __init__(self, tx_sender: TxSender, contract_address: str):
        self._tx_sender = tx_sender
        self._contract_address = contract_address
        self._handlers: dict[str, IntentHandler] = {}

    def register(self, action: str, handler: IntentHandler) -> None:
        self._handlers[action] = handler

    async def process(self, intent: Intent, state: dict) -> IntentResult:
        handler = self._handlers.get(intent.action)
        if not handler:
            return IntentResult(success=False, error=f"Unknown action: {intent.action}")

        try:
            action = await handler(intent, state)
            if action is None:
                return IntentResult(success=False, error="Intent rejected")

            system_id, calldata = action.encode()
            tx_hash = await self._tx_sender.send_execute(
                self._contract_address, system_id, calldata
            )
            return IntentResult(success=True, tx_hash=tx_hash)
        except Exception as e:
            logger.error("Intent processing error: %s", e)
            return IntentResult(success=False, error=str(e))
