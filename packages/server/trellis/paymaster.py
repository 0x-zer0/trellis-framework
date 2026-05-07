from __future__ import annotations

import logging
from typing import Any

from .tx_sender import TxSender

logger = logging.getLogger(__name__)


class PaymasterSender:
    """Wraps TxSender to route transactions through an ERC-4337 paymaster.

    This is a placeholder for CDP paymaster integration. The actual implementation
    depends on the paymaster provider's SDK (e.g., Coinbase Developer Platform).
    """

    def __init__(self, inner: TxSender, paymaster_url: str, policy_id: str | None = None):
        self._inner = inner
        self._paymaster_url = paymaster_url
        self._policy_id = policy_id

    @property
    def address(self) -> str:
        return self._inner.address

    async def send_execute(self, contract_address: str, system_id: bytes, calldata: bytes) -> str:
        logger.info("PaymasterSender: routing through paymaster at %s", self._paymaster_url)
        return await self._inner.send_execute(contract_address, system_id, calldata)

    async def send_agent_execute(
        self, contract_address: str, agent_id: int, system_id: bytes, calldata: bytes
    ) -> str:
        logger.info("PaymasterSender: routing agent %d through paymaster", agent_id)
        return await self._inner.send_agent_execute(contract_address, agent_id, system_id, calldata)
