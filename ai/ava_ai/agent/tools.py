"""Tool registry, permission model and the deterministic calculation tool.

Tools are plain async Python functions with a Pydantic argument model. The registry turns
them into JSON-Schema tool definitions for the model, validates arguments, enforces
permissions and catches failures so the agent loop can recover.

Rule (founder brief §12): the language model never performs sensitive arithmetic itself.
Money/number operations go through `compute`, which uses `decimal.Decimal`.
"""

from __future__ import annotations

import re
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from decimal import ROUND_HALF_EVEN, Decimal, InvalidOperation
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, ValidationError

from ava_ai.agent.types import Permission, ToolSchema
from ava_ai.text_utils import normalise_digits


class ToolArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ToolFailure(Exception):
    """A tool-level failure the model may recover from (shown to the model, logged)."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


@dataclass(frozen=True, slots=True)
class Tool[A: BaseModel]:
    name: str
    description: str
    args_model: type[A]
    permission: Permission
    handler: Callable[[A], Awaitable[dict[str, Any]]]

    def schema(self) -> ToolSchema:
        params = self.args_model.model_json_schema()
        params.pop("title", None)
        return ToolSchema(name=self.name, description=self.description, parameters=params)


@dataclass(slots=True)
class ToolRegistry:
    tools: dict[str, Tool[Any]] = field(default_factory=dict)

    def add(self, tool: Tool[Any]) -> None:
        if not re.fullmatch(r"[a-z][a-z0-9_]{1,48}", tool.name):
            raise ValueError(f"invalid tool name {tool.name!r}")
        if tool.name in self.tools:
            raise ValueError(f"duplicate tool {tool.name!r}")
        self.tools[tool.name] = tool

    def schemas(self, granted: frozenset[Permission]) -> list[ToolSchema]:
        """Only tools the run is allowed to use are shown to the model."""
        return [t.schema() for t in self.tools.values() if t.permission in granted]

    def get(self, name: str) -> Tool[Any] | None:
        return self.tools.get(name)

    @staticmethod
    def parse_args(tool: Tool[Any], raw: dict[str, Any]) -> BaseModel:
        try:
            return tool.args_model.model_validate(raw)
        except ValidationError as exc:
            problems = "; ".join(
                f"{'.'.join(str(p) for p in e['loc']) or 'arguments'}: {e['msg']}"
                for e in exc.errors()[:5]
            )
            raise ToolFailure("invalid_arguments", problems) from None


# --------------------------------------------------------------------------- #
# Deterministic arithmetic (rule 12)
# --------------------------------------------------------------------------- #

_NUMBER = re.compile(r"[-+]?\d+(?:[.,٫]\d+)?")


def parse_amount(raw: str | float | int) -> Decimal:
    """Parse '1,250.50', '125.50 SAR', '٤٥٫٧٥ ر.س', 12 → Decimal. Raises ToolFailure."""
    if isinstance(raw, int | float):
        return Decimal(str(raw))
    text = normalise_digits(str(raw)).replace("٫", ".").replace("٬", ",")
    # thousands separators: "1,250.50" → "1250.50"; a lone comma decimal "45,75" → "45.75"
    if re.search(r"\d,\d{3}(?:\D|$)", text) and "." in text:
        text = text.replace(",", "")
    match = _NUMBER.search(text.replace(" ", ""))
    if not match:
        raise ToolFailure("not_a_number", f"No number found in {raw!r}.")
    try:
        return Decimal(match.group(0).replace(",", "."))
    except InvalidOperation:
        raise ToolFailure("not_a_number", f"Could not parse {raw!r}.") from None


class ComputeArgs(ToolArgs):
    operation: Literal[
        "sum",
        "difference",
        "product",
        "average",
        "min",
        "max",
        "percent_change",
        "percent_of",
        "ratio",
    ]
    values: list[str] = Field(
        min_length=1,
        max_length=50,
        description="Numbers or amounts as text, e.g. '125.50 SAR' or '٤٥'. Order matters "
        "for difference/percent_change/percent_of/ratio (first is the base). "
        "percent_of: [base, percent] → base × percent / 100 (e.g. a 10% tip on a total).",
    )
    decimals: int = Field(default=2, ge=0, le=6)


def _q(value: Decimal, decimals: int) -> str:
    return str(value.quantize(Decimal(1).scaleb(-decimals), rounding=ROUND_HALF_EVEN))


async def compute(args: ComputeArgs) -> dict[str, Any]:
    nums = [parse_amount(v) for v in args.values]
    op = args.operation
    if op in {"difference", "percent_change", "percent_of", "ratio"} and len(nums) != 2:
        raise ToolFailure("invalid_arguments", f"'{op}' needs exactly two values.")
    if op == "sum":
        result = sum(nums, Decimal(0))
    elif op == "difference":
        result = nums[1] - nums[0]
    elif op == "product":
        result = Decimal(1)
        for n in nums:
            result *= n
    elif op == "percent_of":
        result = nums[0] * nums[1] / Decimal(100)
    elif op == "average":
        result = sum(nums, Decimal(0)) / Decimal(len(nums))
    elif op == "min":
        result = min(nums)
    elif op == "max":
        result = max(nums)
    elif op == "percent_change":
        if nums[0] == 0:
            raise ToolFailure("division_by_zero", "The base value is zero.")
        result = (nums[1] - nums[0]) / nums[0] * Decimal(100)
    else:  # ratio
        if nums[0] == 0:
            raise ToolFailure("division_by_zero", "The base value is zero.")
        result = nums[1] / nums[0]
    return {
        "operation": op,
        "inputs": [str(n) for n in nums],
        "result": _q(result, args.decimals),
        "engine": "decimal",
    }


def compute_tool() -> Tool[ComputeArgs]:
    return Tool(
        name="compute",
        description=(
            "Exact arithmetic on numbers or money amounts (sum, difference, product, average, "
            "min, max, percent_change, percent_of, ratio). ALWAYS use this instead of "
            "calculating yourself."
        ),
        args_model=ComputeArgs,
        permission="read",
        handler=compute,
    )
