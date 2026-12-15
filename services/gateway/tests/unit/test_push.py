import asyncio
import unittest

from fastapi.testclient import TestClient

from src.adapters import events
from src.entrypoints.api import app


class EventTests(unittest.IsolatedAsyncioTestCase):
    def test_stream_requires_authentication(self):
        self.assertEqual(TestClient(app).get("/events").status_code, 401)

    async def test_private_shared_and_disconnect(self):
        alice, bob = events.stream("alice"), events.stream("bob")
        for stream in (alice, bob):
            self.assertEqual(await anext(stream), "data: refresh\n\n")
        waiting = asyncio.create_task(anext(bob))
        await asyncio.to_thread(events.publish, "alice")
        await asyncio.wait_for(anext(alice), 1)
        self.assertFalse(waiting.done())
        events.publish(None)
        await asyncio.wait_for(waiting, 1)
        await asyncio.wait_for(anext(alice), 1)
        await alice.aclose()
        await bob.aclose()
        self.assertFalse(events._listeners)
