#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — TohoAIStudio External Protocol Client (Gemini / Google Gemini).
Invoked by `MiniApps/TohoAIStudio/Programs/` when routing requests to Google Gemini.
"""

from __future__ import annotations

import argparse
import json
import os
import urllib.request
from typing import Any, Dict, List, Optional

PROTOCOL_SPEC: Dict[str, str] = {
    "name": "Gemini",
    "provider": "Google Gemini",
    "default_model": "gemini-2.5-flash",
    "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
    "env_key": "GEMINI_API_KEY",
    "auth_header": "x-goog-api-key",
    "auth_prefix": "",
    "parent_program": "../../Programs/Python/gateway_server.py",
}


def build_request_payload(prompt: str, model: Optional[str] = None, system_prompt: str = "") -> Dict[str, Any]:
    mdl = model or PROTOCOL_SPEC["default_model"]
    if PROTOCOL_SPEC["name"] == "Gemini":
        parts = [{"text": f"{system_prompt}\n\n{prompt}".strip()}]
        return {"contents": [{"role": "user", "parts": parts}]}
    if PROTOCOL_SPEC["name"] == "Claude":
        payload: Dict[str, Any] = {
            "model": mdl,
            "max_tokens": 2048,
            "messages": [{"role": "user", "content": prompt}],
        }
        if system_prompt:
            payload["system"] = system_prompt
        return payload
    messages: List[Dict[str, str]] = []
    if system_prompt:
        messages.append({"role": "system", "content": system_prompt})
    messages.append({"role": "user", "content": prompt})
    return {"model": mdl, "messages": messages}


def send_prompt(prompt: str, model: Optional[str] = None, api_key: Optional[str] = None, dry_run: bool = False) -> Dict[str, Any]:
    mdl = model or PROTOCOL_SPEC["default_model"]
    url = PROTOCOL_SPEC["endpoint"].format(model=mdl)
    payload = build_request_payload(prompt, model=mdl)
    key = api_key or os.environ.get(PROTOCOL_SPEC["env_key"], "")
    if dry_run or not key:
        return {
            "ok": True,
            "mode": "dry_run" if dry_run else "missing_api_key",
            "protocol": PROTOCOL_SPEC["name"],
            "provider": PROTOCOL_SPEC["provider"],
            "model": mdl,
            "endpoint": url,
            "payload": payload,
        }
    headers = {
        "Content-Type": "application/json",
        PROTOCOL_SPEC["auth_header"]: f"{PROTOCOL_SPEC['auth_prefix']}{key}",
    }
    if PROTOCOL_SPEC["name"] == "Claude":
        headers["anthropic-version"] = "2023-06-01"
    req = urllib.request.Request(
        url,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers=headers,
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return {"ok": True, "status": resp.status, "response": json.loads(resp.read().decode("utf-8"))}


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=f"TohoAIStudio Protocol Client ({PROTOCOL_SPEC['name']})")
    parser.add_argument("--prompt", default="こんにちは、Toho-Studio v3.0.0 の接続テストです。")
    parser.add_argument("--model", default=None)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--spec", action="store_true")
    args = parser.parse_args(argv)
    if args.spec:
        print(json.dumps(PROTOCOL_SPEC, ensure_ascii=False, indent=2))
        return 0
    print(json.dumps(send_prompt(args.prompt, model=args.model, dry_run=args.dry_run), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
