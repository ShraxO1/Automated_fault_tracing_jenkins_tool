from __future__ import annotations

import re
from typing import Dict, Any

from normalization.normalizer import NormalizedLog


EXCEPTION_RE = re.compile(r"(?P<exc>[A-Za-z0-9_.]+Exception)(?:: (?P<msg>.+))?")
TEST_RE = re.compile(r"(test_[A-Za-z0-9_]+)")


def summarize(log: NormalizedLog) -> Dict[str, Any]:
    text = "\n".join(e.raw for e in log.events)

    exc_match = EXCEPTION_RE.search(text)
    test_match = TEST_RE.search(text)

    exception = exc_match.group("exc") if exc_match else None
    message = exc_match.group("msg") if exc_match else None
    test_name = test_match.group(1) if test_match else None

    summary = "Build failed."
    if exception:
        summary = exception
        if message:
            summary = f"{exception}: {message}"
    if test_name:
        summary += f" (failing test: {test_name})"

    # simple primary file heuristic
    primary_file = None
    stack_files = []
    for line in text.splitlines():
        if ".java" in line or ".py" in line:
            stack_files.append(line.strip())
            if primary_file is None:
                primary_file = line.strip()

    return {
        "exception": exception,
        "message": message,
        "test_name": test_name,
        "summary": summary,
        "primary_file": primary_file,
        "stack_files": stack_files,
    }
