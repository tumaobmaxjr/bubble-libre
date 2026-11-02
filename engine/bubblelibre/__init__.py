"""BubbleLibre reference engine (ADR-0002)."""

from .scan import ScanError, ScanResult, scan
from .template import Template, TemplateError, load

__all__ = ["scan", "ScanError", "ScanResult", "load", "Template", "TemplateError"]
