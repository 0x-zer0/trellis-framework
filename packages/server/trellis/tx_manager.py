from __future__ import annotations

import asyncio
import logging
from typing import Any

from web3 import AsyncWeb3

from .tx_sender import TxSender

logger = logging.getLogger(__name__)


class TxManager:
    def __init__(self, w3: AsyncWeb3, chain_id: int = 8453):
        self._w3 = w3
        self._chain_id = chain_id
        self._senders: dict[str, TxSender] = {}
        self._pending: list[str] = []

    def add_key(self, private_key: str) -> str:
        sender = TxSender.from_key(self._w3, private_key, self._chain_id)
        self._senders[sender.address] = sender
        logger.info("Added sender %s", sender.address)
        return sender.address

    def get_sender(self, address: str) -> TxSender:
        return self._senders[address]

    @property
    def addresses(self) -> list[str]:
        return list(self._senders.keys())

    @property
    def default_sender(self) -> TxSender:
        return next(iter(self._senders.values()))

    async def send_batch(
        self, contract_address: str, calls: list[tuple[bytes, bytes]], sender: TxSender | None = None
    ) -> list[str]:
        s = sender or self.default_sender
        hashes = []
        for system_id, calldata in calls:
            tx_hash = await s.send_execute(contract_address, system_id, calldata)
            hashes.append(tx_hash)
            self._pending.append(tx_hash)
        return hashes

    async def wait_for(self, tx_hash: str, timeout: float = 60.0) -> dict:
        receipt = await self._w3.eth.wait_for_transaction_receipt(tx_hash, timeout=timeout)
        if tx_hash in self._pending:
            self._pending.remove(tx_hash)
        return dict(receipt)

    @property
    def pending_count(self) -> int:
        return len(self._pending)
