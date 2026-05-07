from __future__ import annotations

import asyncio
import logging
from typing import Any

from .tx_sender import TxSender
from .state_observer import StateObserver
from .types import Action, DecisionFn

logger = logging.getLogger(__name__)


class AgentRunner:
    def __init__(
        self,
        decisions: dict[str, DecisionFn],
        tick_interval: float = 15.0,
        sync_url: str | None = None,
    ):
        self._decisions = decisions
        self._tick_interval = tick_interval
        self._sync_url = sync_url
        self._senders: dict[int, TxSender] = {}
        self._running = False

    def assign_sender(self, agent_id: int, sender: TxSender) -> None:
        self._senders[agent_id] = sender

    async def start(self, server: Any = None) -> None:
        self._running = True
        observer: StateObserver | None = None

        if self._sync_url:
            observer = StateObserver(self._sync_url)
            asyncio.create_task(observer.start())
            await observer.wait_connected()

        logger.info(
            "AgentRunner started (tick=%.1fs, agents=%d)", self._tick_interval, len(self._senders)
        )

        while self._running:
            state = observer.state if observer else (server.state if server else {})
            agents = state.get("agents", {})

            tasks = []
            for agent_id, sender in self._senders.items():
                agent_data = agents.get(str(agent_id), agents.get(agent_id, {}))
                if not agent_data:
                    continue
                agent_data["id"] = agent_id
                for role, decide_fn in self._decisions.items():
                    tasks.append(self._decide_and_act(agent_id, agent_data, state, decide_fn, sender, server))

            if tasks:
                await asyncio.gather(*tasks, return_exceptions=True)

            await asyncio.sleep(self._tick_interval)

    async def _decide_and_act(
        self,
        agent_id: int,
        agent: dict,
        state: dict,
        decide_fn: DecisionFn,
        sender: TxSender,
        server: Any,
    ) -> None:
        try:
            action = await decide_fn(agent, state)
            if action is None:
                return

            system_id, calldata = action.encode()
            contract_address = server.contract.address if server else ""
            tx_hash = await sender.send_agent_execute(contract_address, agent_id, system_id, calldata)
            logger.info("Agent %d acted: %s → %s", agent_id, type(action).__name__, tx_hash)
        except Exception as e:
            logger.error("Agent %d decision error: %s", agent_id, e)

    def stop(self) -> None:
        self._running = False

    def run(self) -> None:
        asyncio.run(self.start())
