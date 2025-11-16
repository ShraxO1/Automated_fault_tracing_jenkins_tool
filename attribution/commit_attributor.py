from __future__ import annotations

from dataclasses import dataclass
from typing import List, Dict, Any


@dataclass
class Commit:
    sha: str
    author: str
    message: str
    changed_files: List[str]
    lines_changed: int | None = None
    is_dependency_change: bool = False
    is_config_change: bool = False
    build_index: int | None = None  # 0 = current build, 1 = previous, etc.


@dataclass
class AttributionInput:
    stack_files: List[str]
    test_names: List[str]
    failing_module: str | None
    author_history: Dict[str, int]


class CommitAttributor:
    WEIGHTS = {
        "file_correlation": 3.0,
        "test_correlation": 2.5,
        "temporal_proximity": 2.0,
        "author_history": 1.5,
        "message_semantics": 1.5,
        "code_churn": 1.0,
        "dependency_changes": 2.0,
        "config_changes": 1.8,
    }

    def score_commits(
        self,
        commits: List[Commit],
        ctx: AttributionInput,
    ) -> List[Dict[str, Any]]:
        results: List[Dict[str, Any]] = []

        for c in commits:
            score = 0.0
            details: Dict[str, float] = {}

            # File correlation
            fc_raw = 0.0
            for f in c.changed_files:
                for sf in ctx.stack_files:
                    if f in sf or sf in f:
                        fc_raw += 3.0
                if ctx.failing_module and ctx.failing_module in f:
                    fc_raw += 1.5
            details["file_correlation"] = fc_raw * self.WEIGHTS["file_correlation"]
            score += details["file_correlation"]

            # Test correlation
            tc_raw = 0.0
            lower_msg = c.message.lower()
            for t in ctx.test_names:
                if t in lower_msg:
                    tc_raw += 2.0
            details["test_correlation"] = tc_raw * self.WEIGHTS["test_correlation"]
            score += details["test_correlation"]

            # Temporal proximity
            tp_raw = 0.5
            if c.build_index == 0:
                tp_raw = 2.0
            elif c.build_index is not None and c.build_index <= 3:
                tp_raw = 1.0
            details["temporal_proximity"] = tp_raw * self.WEIGHTS["temporal_proximity"]
            score += details["temporal_proximity"]

            # Author history
            ah_raw = 0.0
            prior = ctx.author_history.get(c.author, 0)
            if prior > 3:
                ah_raw = 1.5
            elif prior == 0:
                ah_raw = 0.5
            details["author_history"] = ah_raw * self.WEIGHTS["author_history"]
            score += details["author_history"]

            # Message semantics
            ms_raw = 0.0
            if any(k in lower_msg for k in ["fix", "bug", "issue"]):
                ms_raw += 1.0
            if any(k in lower_msg for k in ["refactor", "cleanup"]):
                ms_raw += 0.5
            if any(k in lower_msg for k in ["wip", "draft"]):
                ms_raw -= 0.5
            details["message_semantics"] = ms_raw * self.WEIGHTS["message_semantics"]
            score += details["message_semantics"]

            # Code churn
            cc_raw = 0.0
            if c.lines_changed is not None:
                if c.lines_changed > 500:
                    cc_raw += 0.5
                elif c.lines_changed > 100:
                    cc_raw += 1.0
                else:
                    cc_raw += 0.3
            details["code_churn"] = cc_raw * self.WEIGHTS["code_churn"]
            score += details["code_churn"]

            # Dependency / config changes
            dc_raw = 2.0 if c.is_dependency_change else 0.0
            cfg_raw = 1.8 if c.is_config_change else 0.0
            details["dependency_changes"] = dc_raw * self.WEIGHTS["dependency_changes"]
            details["config_changes"] = cfg_raw * self.WEIGHTS["config_changes"]
            score += details["dependency_changes"] + details["config_changes"]

            results.append(
                {
                    "sha": c.sha,
                    "author": c.author,
                    "message": c.message,
                    "score": score,
                    "factors": details,
                }
            )

        results.sort(key=lambda r: r["score"], reverse=True)
        return results
