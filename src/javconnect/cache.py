"""Opt-in bounded process-memory cache for fixed synthetic demo records."""
from collections import OrderedDict
from time import monotonic

from javconnect.sdk import Record


class DemoCache:
    def __init__(self, *, ttl=60, capacity=64, clock=monotonic):
        if type(ttl) is not int or not 1 <= ttl <= 300 or type(capacity) is not int or not 1 <= capacity <= 128:
            raise ValueError("Invalid cache settings")
        self.ttl, self.capacity, self.clock = ttl, capacity, clock
        self._data = OrderedDict()

    def clear(self):
        self._data.clear()

    def purge(self):
        now = self.clock()
        for key in tuple(self._data):
            if self._data[key][0] <= now:
                del self._data[key]

    def get(self, key):
        self.purge()
        if key not in self._data:
            return None
        self._data.move_to_end(key)
        return self._data[key][1]

    def put(self, key, value):
        if not isinstance(key, str) or len(key) > 800 or not isinstance(value, tuple) or len(value) > 100:
            raise ValueError("Invalid cache entry")
        if any(not isinstance(r, Record) or r.source != "fixture" for r in value):
            raise ValueError("Only synthetic fixture records are cacheable")
        self.purge()
        self._data[key] = (self.clock() + self.ttl, value)
        self._data.move_to_end(key)
        while len(self._data) > self.capacity:
            self._data.popitem(last=False)
