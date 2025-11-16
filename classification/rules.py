from __future__ import annotations

from pathlib import Path
from typing import Any, Dict, List, Tuple

import re
import yaml

from normalization.normalizer import NormalizedLog

_TAXONOMY_CACHE: Dict[str, Any] = {}


def load_taxonomy(path: str | None = None) -> Dict[str, Any]:
    global _TAXONOMY_CACHE
    if path is None:
        path = str(Path(__file__).resolve().parent.parent / "taxonomy.yaml")
    if not _TAXONOMY_CACHE:
        with open(path, "r", encoding="utf-8") as f:
            data = yaml.safe_load(f)
        _TAXONOMY_CACHE = data.get("failure_taxonomy", {})
    return _TAXONOMY_CACHE


def _iter_categories(taxonomy: Dict[str, Any]):
    for domain, domain_cfg in taxonomy.items():
        for cat, cat_cfg in domain_cfg.items():
            if isinstance(cat_cfg, dict) and "patterns" not in cat_cfg:
                for subcat, subcat_cfg in cat_cfg.items():
                    yield f"{domain}:{cat}:{subcat}", subcat_cfg
            else:
                yield f"{domain}:{cat}", cat_cfg


def classify_by_rules(
    log: NormalizedLog,
    taxonomy: Dict[str, Any] | None = None,
) -> Tuple[str | None, float, List[str]]:
    """
    Lightweight hierarchical rule engine.
    """
    if taxonomy is None:
        taxonomy = load_taxonomy()
    text = "\n".join(e.raw for e in log.events)

    best_label = None
    best_score = 0.0
    best_snippets: List[str] = []

    for path, cfg in _iter_categories(taxonomy):
        weight = cfg.get("weight", 1)
        patterns = cfg.get("patterns", [])
        context_patterns = cfg.get("context_patterns", [])
        local_score = 0.0
        local_snippets: List[str] = []

        for p in patterns:
            regex = p.get("regex")
            if not regex:
                continue
            conf = float(p.get("confidence", 0.5))
            ctx_required = bool(p.get("context_required", False))

            matches = list(re.finditer(regex, text))
            if not matches:
                continue

            if ctx_required and context_patterns:
                ctx_hit = any(re.search(cp, text) for cp in context_patterns)
                if not ctx_hit:
                    continue

            local_score += len(matches) * conf * weight
            for m in matches[:3]:
                local_snippets.append(text[m.start() : m.end()])

        if local_score > best_score:
            best_score = local_score
            best_label = path
            best_snippets = local_snippets

    confidence = min(best_score / 100.0, 1.0) if best_label else 0.0
    return best_label, confidence, best_snippets
