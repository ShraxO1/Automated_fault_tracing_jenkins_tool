from dataclasses import dataclass
from typing import List


@dataclass
class LogEvent:
    raw: str


@dataclass
class NormalizedLog:
    events: List[LogEvent]


def normalize_log(text: str) -> NormalizedLog:
    """
    Very small normalizer: split lines, keep as-is.
    """
    events = [LogEvent(raw=line.rstrip("\n")) for line in text.splitlines()]
    return NormalizedLog(events=events)
