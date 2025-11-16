from __future__ import annotations

from typing import Dict, Any


def to_markdown(build_id: str, analysis: Dict[str, Any]) -> str:
    """
    Simple markdown report for a single build.
    """
    label = analysis.get("label")
    cr = analysis.get("confidence_rule")
    cm = analysis.get("confidence_ml")
    summary = analysis.get("summary", {}).get("summary")

    attr = analysis.get("attribution") or []
    top = attr[0] if attr else {"sha": "n/a", "score": 0}

    rule_snippets = analysis.get("rule_snippets") or []
    snippet_block = "\n".join(rule_snippets[:5])

    md = f"# Build Report: {build_id}\n\n"
    md += f"**Category**: `{label}`\n\n"
    md += f"- Rule confidence: {cr}\n"
    md += f"- ML confidence: {cm}\n\n"
    md += "## Summary\n"
    md += f"{summary}\n\n"
    md += "## Top Suspect Commit\n"
    md += f"- SHA: `{top.get('sha')}`\n"
    md += f"- Score: {top.get('score')}\n\n"
    if snippet_block:
        md += "## Matched Snippets\n"
        md += "```text\n" + snippet_block + "\n```\n"
    return md
