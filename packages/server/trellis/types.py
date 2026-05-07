from __future__ import annotations

import abc
from dataclasses import dataclass, field
from typing import Any, Callable, Awaitable


@dataclass
class Action(abc.ABC):
    @abc.abstractmethod
    def encode(self) -> tuple[bytes, bytes]:
        """Return (systemId, calldata) for onchain execution."""
        ...


@dataclass
class Intent:
    action: str
    params: dict[str, Any] = field(default_factory=dict)
    sender: str | None = None


@dataclass
class IntentResult:
    success: bool
    tx_hash: str | None = None
    error: str | None = None


@dataclass
class ServerConfig:
    rpc_url: str
    contract_address: str
    abi: list[dict]
    chain_id: int = 8453
    poll_interval: float = 2.0
    checkpoint_file: str | None = None


@dataclass
class AgentConfig:
    sync_url: str | None = None
    tick_interval: float = 15.0
    private_keys: list[str] = field(default_factory=list)


EventHandler = Callable[[dict, dict], None]
DecisionFn = Callable[[dict, dict], Awaitable[Action | None]]
IntentHandler = Callable[[Intent, dict], Awaitable[Action | None]]
