"""Coalesce committed changes into account-scoped refresh signals."""
import asyncio
import threading

_lock = threading.Lock()
_listeners = {}


def publish(owner):
    # Called by the RabbitMQ consumer thread after the transaction commits.
    with _lock:
        for changed, (account, loop) in _listeners.items():
            if owner is None or account == owner:
                loop.call_soon_threadsafe(changed.set)


async def stream(owner):
    changed = asyncio.Event()
    with _lock:
        _listeners[changed] = (owner, asyncio.get_running_loop())
    try:
        # Reconcile changes missed while disconnected, including deleted jobs.
        yield "data: refresh\n\n"
        while True:
            try:
                await asyncio.wait_for(changed.wait(), timeout=20)
                changed.clear()
                yield "data: refresh\n\n"
            except asyncio.TimeoutError:
                yield ": keepalive\n\n"
    finally:
        with _lock:
            _listeners.pop(changed, None)
