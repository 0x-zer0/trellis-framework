from __future__ import annotations

import asyncio
import logging
from typing import Any

from eth_account import Account
from eth_account.signers.local import LocalAccount
from web3 import AsyncWeb3
from web3.types import TxParams

logger = logging.getLogger(__name__)


class TxSender:
    def __init__(self, w3: AsyncWeb3, account: LocalAccount, chain_id: int = 8453):
        self._w3 = w3
        self._account = account
        self._chain_id = chain_id
        self._nonce_lock = asyncio.Lock()
        self._nonce: int | None = None

    @property
    def address(self) -> str:
        return self._account.address

    async def _get_nonce(self) -> int:
        async with self._nonce_lock:
            if self._nonce is None:
                self._nonce = await self._w3.eth.get_transaction_count(self._account.address)
            nonce = self._nonce
            self._nonce += 1
            return nonce

    async def send(self, to: str, data: bytes, value: int = 0) -> str:
        nonce = await self._get_nonce()
        gas_price = await self._w3.eth.gas_price

        tx: TxParams = {
            "to": self._w3.to_checksum_address(to),
            "data": data,
            "value": value,
            "nonce": nonce,
            "chainId": self._chain_id,
            "gas": 500_000,
            "gasPrice": gas_price,
        }

        try:
            tx["gas"] = await self._w3.eth.estimate_gas(tx)
        except Exception:
            logger.warning("Gas estimation failed, using default 500k")

        signed = self._account.sign_transaction(tx)
        tx_hash = await self._w3.eth.send_raw_transaction(signed.raw_transaction)
        logger.info("Sent tx %s (nonce=%d)", tx_hash.hex(), nonce)
        return tx_hash.hex()

    async def send_execute(self, contract_address: str, system_id: bytes, calldata: bytes) -> str:
        from eth_abi import encode

        data = bytes.fromhex("61461954") + encode(["bytes32", "bytes"], [system_id, calldata])
        return await self.send(contract_address, data)

    async def send_agent_execute(
        self, contract_address: str, agent_id: int, system_id: bytes, calldata: bytes
    ) -> str:
        from eth_abi import encode

        data = bytes.fromhex("1b71f00f") + encode(
            ["uint256", "bytes32", "bytes"], [agent_id, system_id, calldata]
        )
        return await self.send(contract_address, data)

    def reset_nonce(self) -> None:
        self._nonce = None

    @classmethod
    def from_key(cls, w3: AsyncWeb3, private_key: str, chain_id: int = 8453) -> TxSender:
        account = Account.from_key(private_key)
        return cls(w3, account, chain_id)
