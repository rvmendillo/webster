#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["fsrs==6.3.4"]
# ///
"""Writes the review histories that LacunaKit's scheduler is compared with: 500 cards reviewed by py-fsrs 6.3.4.

    uv run scripts/fsrs-histories.py > ios/LacunaKit/Tests/LacunaKitTests/Fixtures/fsrs-histories.json

Each history is {"retention": r, "reviews": [[days since the last review, rating 1-3, stability, difficulty, days to the next review], ...]}.
"""
import json
import random
from datetime import datetime, timedelta, timezone

from fsrs import Card, Rating, Scheduler

rng = random.Random(6)
out = []
for n in range(500):
    retention = rng.choice([0.8, 0.85, 0.9, 0.95])
    # no learning steps: the study session itself repeats a missed word
    scheduler = Scheduler(desired_retention=retention, learning_steps=(), relearning_steps=(), enable_fuzzing=False)
    card, at, reviews = Card(), datetime(2026, 1, 1, tzinfo=timezone.utc), []
    for k in range(rng.randint(1, 14)):
        days = 0 if k == 0 else rng.choice([0, 1, 2, rng.randint(3, 30), rng.randint(3, 400), max(1, (card.due - card.last_review).days)])
        at += timedelta(days=days)
        rating = rng.choices([1, 2, 3], [2, 2, 6])[0]
        card, _ = scheduler.review_card(card, Rating(rating), at)
        reviews.append([days, rating, card.stability, card.difficulty, (card.due - at).days])
    out.append({"retention": retention, "reviews": reviews})
print(json.dumps(out, separators=(",", ":")))
