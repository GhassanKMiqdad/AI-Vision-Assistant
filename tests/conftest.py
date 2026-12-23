"""A developer's `.env` must not change test results; the opt-in live run does need it."""

import os

if os.environ.get("AVA_AGENT_EVAL_LIVE") != "1":
    os.environ.setdefault("AVA_ENV_FILE", "")
