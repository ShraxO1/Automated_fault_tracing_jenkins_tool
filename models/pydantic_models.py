from __future__ import annotations

from typing import List, Optional

from pydantic import BaseModel


class CommitModel(BaseModel):
    sha: str
    author: str
    message: str
    changed_files: List[str]
    lines_changed: Optional[int] = None
    is_dependency_change: bool = False
    is_config_change: bool = False
    build_index: Optional[int] = None


class BuildMetadata(BaseModel):
    job_name: Optional[str] = None
    platform: Optional[str] = None
    language: Optional[str] = None
    build_tool: Optional[str] = None


class IngestRequest(BaseModel):
    build_id: str
    log: str
    metadata: Optional[BuildMetadata] = None
    commits: List[CommitModel] = []


class TrainingSample(BaseModel):
    text: str
    label: str
