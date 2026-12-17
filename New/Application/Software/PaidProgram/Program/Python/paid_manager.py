#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — PaidProgram Pricing, Trial Ad & Super Bundle Engine (Python Companion).

Exact parity with `PaidEntitlementEngine.swift` and `MaikingBook/guide.md` pricing &
trial-ad cumulative duration tables.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any, Dict, List, Optional

# guide.md exact pricing tables (JPY)
ADS_FREE_PRICING: Dict[str, Dict[str, int]] = {
    "processing": {"time": 100, "day": 200, "week": 1000, "month": 4000, "year": 25000},
    "store": {"time": 100, "day": 300, "week": 1500, "month": 6000, "year": 35000},
    "trial": {"time": 300, "day": 1000, "week": 5000, "month": 20000, "year": 100000},
    "bundle3": {"time": 1000, "day": 5000, "week": 25000, "month": 100000, "year": 650000},
}

CLOUD_PRICING: Dict[str, Dict[str, int]] = {
    "backup": {"time": 100, "day": 200, "week": 1000, "month": 4000, "year": 25000},
    "synchronization": {"time": 100, "day": 200, "week": 1000, "month": 4000, "year": 25000},
    "both": {"time": 200, "day": 400, "week": 2000, "month": 8000, "year": 50000},
}

SUPER_BUNDLE_PRICES: Dict[str, int] = {
    "single": 5000,
    "bundleSet": 7000,
    "withMonthlyAdsFree": 10000,
    "withMonthlyCloudFree": 10000,
    "withBestAI": 15000,
    "ultimateAll": 20000,
}

APP_EXTENSION_PRICES: Dict[str, Dict[str, int]] = {
    "movieMaker": {"apple": 1500, "adobe": 1500, "originalSupport": 500, "bundle": 2500},
    "characterMaker": {"apple": 1500, "adobe": 1500, "originalSupport": 500, "bundle": 2500},
    "soundMaker": {"apple": 1500, "adobe": 1500, "originalSupport": 500, "bundle": 2500},
    "slidesScenarioMaker": {"apple": 1000, "powerPoint": 1000, "originalSupport": 500, "bundle": 2000},
}


def ads_free_price_jpy(product: str, unit: str, quantity: int = 1) -> int:
    q = max(1, int(quantity))
    if product == "bundle3" and unit == "year" and q == 12:
        return 7_250_000
    base = ADS_FREE_PRICING[product][unit]
    return base * q


def cloud_price_jpy(product: str, unit: str, quantity: int = 1) -> int:
    q = max(1, int(quantity))
    return CLOUD_PRICING[product][unit] * q


def ai_trial_ad_seconds(plan_id: str, prompt_index: int) -> int:
    """
    guide.md cumulative AI Trial Ad duration table (Free plan baseline):
    1..5 -> 10s, 6..10 -> 40s, 11..50 -> 60s, 51..100 -> 90s, 101..500 -> 120s, 501..1000 -> 190s, 1001+ -> 240s.
    Paid plan tiers scale down wait durations proportionally.
    """
    n = max(1, int(prompt_index))
    if n <= 5:
        base = 10
    elif n <= 10:
        base = 40
    elif n <= 50:
        base = 60
    elif n <= 100:
        base = 90
    elif n <= 500:
        base = 120
    elif n <= 1000:
        base = 190
    else:
        base = 240

    multipliers = {
        "free": 1.0,
        "lite": 0.75,
        "normal": 0.5,
        "plus": 0.35,
        "superplus": 0.2,
        "superpremium": 0.0,
    }
    mult = multipliers.get(plan_id.lower(), 1.0)
    return int(round(base * mult))


def cloud_trial_ad_seconds(unit: str, quantity: int = 1) -> int:
    table = {"time": 30, "day": 60, "week": 180, "month": 360, "year": 720}
    return table[unit] * max(1, int(quantity))


def build_super_bundle_steps(tier: str) -> List[Dict[str, Any]]:
    """Ordered sequential blackout -> activate -> verify steps for Super Bundle activation."""
    steps = [
        {"step": 1, "component": "App_Extension (All 4 Softwares)", "blackout_seconds": 1.5, "action": "unlock_all_extensions"},
        {"step": 2, "component": "Original Support & Performance Booster", "blackout_seconds": 1.0, "action": "enable_booster"},
    ]
    if tier in ("bundleSet", "withMonthlyAdsFree", "withMonthlyCloudFree", "withBestAI", "ultimateAll"):
        steps.append({"step": 3, "component": "Extension Tier 300円プラン", "blackout_seconds": 1.0, "action": "set_ext_tier_300"})
    if tier in ("withMonthlyAdsFree", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "component": "月間おまとめ３種類広告フリー券", "blackout_seconds": 1.0, "action": "grant_ads_free_month"})
    if tier in ("withMonthlyCloudFree", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "component": "月間バックアップ＆同期フリー券", "blackout_seconds": 1.0, "action": "grant_cloud_free_month"})
    if tier in ("withBestAI", "ultimateAll"):
        steps.append({"step": len(steps) + 1, "component": "AI最強利用券 (SuperPremium)", "blackout_seconds": 1.5, "action": "grant_best_ai"})
    steps.append({"step": len(steps) + 1, "component": "Local_Security_Linux 整合性検証", "blackout_seconds": 0.8, "action": "verify_activation"})
    return steps


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 PaidProgram Manager")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_ads = sub.add_parser("quote-ads")
    p_ads.add_argument("--product", choices=list(ADS_FREE_PRICING), required=True)
    p_ads.add_argument("--unit", choices=["time", "day", "week", "month", "year"], required=True)
    p_ads.add_argument("--quantity", type=int, default=1)

    p_cld = sub.add_parser("quote-cloud")
    p_cld.add_argument("--product", choices=list(CLOUD_PRICING), required=True)
    p_cld.add_argument("--unit", choices=["time", "day", "week", "month", "year"], required=True)
    p_cld.add_argument("--quantity", type=int, default=1)

    p_ai = sub.add_parser("trial-ai")
    p_ai.add_argument("--plan", default="free")
    p_ai.add_argument("--prompt-index", type=int, required=True)

    p_sb = sub.add_parser("super-bundle-plan")
    p_sb.add_argument("--tier", choices=list(SUPER_BUNDLE_PRICES), required=True)

    args = parser.parse_args(argv)
    if args.cmd == "quote-ads":
        print(json.dumps({"price_jpy": ads_free_price_jpy(args.product, args.unit, args.quantity)}))
    elif args.cmd == "quote-cloud":
        print(json.dumps({"price_jpy": cloud_price_jpy(args.product, args.unit, args.quantity)}))
    elif args.cmd == "trial-ai":
        print(json.dumps({"seconds": ai_trial_ad_seconds(args.plan, args.prompt_index)}))
    elif args.cmd == "super-bundle-plan":
        print(json.dumps({
            "tier": args.tier,
            "price_jpy": SUPER_BUNDLE_PRICES[args.tier],
            "steps": build_super_bundle_steps(args.tier),
        }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
