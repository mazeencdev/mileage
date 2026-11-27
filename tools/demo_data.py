#!/usr/bin/env python3
"""Writes a fictional data.json for screenshots and the demo video.

Usage: python3 tools/demo_data.py <output-folder>
Then launch with BUDGETPLANNER_DATA_DIR=<output-folder>. Nothing here is real data.
"""
import datetime as dt
import json
import random
import sys
import uuid

random.seed(7)
now = dt.datetime.now().replace(hour=17, minute=30, second=0, microsecond=0)


def iso(d):
    return d.strftime("%Y-%m-%dT%H:%M:%SZ")


def uid():
    return str(uuid.uuid4()).upper()


merchants = {
    "Groceries": [("Trader Joe's", 28, 85), ("Kroger", 35, 110), ("Aldi", 22, 60)],
    "Gas": [("Shell", 34, 52), ("QuikTrip", 30, 48)],
    "Dining Out": [("Chipotle", 11, 16), ("Starbucks", 5, 9), ("Sweetgreen", 13, 18), ("Shake Shack", 14, 24)],
    "Shopping": [("Target", 18, 75), ("Amazon", 12, 60), ("Uniqlo", 30, 70)],
    "Entertainment": [("AMC Theatres", 16, 32), ("Steam", 10, 40)],
    "Subscriptions": [("Spotify", 11.99, 11.99), ("Netflix", 15.49, 15.49)],
    "Health": [("CVS Pharmacy", 8, 30), ("Planet Fitness", 24.99, 24.99)],
}
rates = {"Groceries": .28, "Gas": .2, "Dining Out": .5, "Shopping": .16, "Entertainment": .08,
         "Subscriptions": .03, "Health": .05}

tx = []
for d in range(1, 62):
    day = now - dt.timedelta(days=d)
    # A little less spending this month than last, so the insights have something nice to say.
    damp = 0.85 if day.month == now.month else 1.0
    for cat, rate in rates.items():
        if random.random() < rate * damp:
            name, lo, hi = random.choice(merchants[cat])
            amt = round(random.uniform(lo, hi), 2)
            tx.append({"id": uid(), "date": iso(day - dt.timedelta(hours=random.randint(0, 8))), "amount": amt,
                       "category": cat, "note": name, "bankKey": f"chk|{uid()}", "merchant": name.lower()})
# Things the app correctly leaves out of spending.
for d in (3, 33):
    day = now - dt.timedelta(days=d)
    tx.append({"id": uid(), "date": iso(day), "amount": 420.00, "category": "Other", "note": "Toyota Financial",
               "bankKey": f"chk|{uid()}", "merchant": "toyota financial", "excluded": True,
               "excludedReason": "Matches bill: Car payment"})
    tx.append({"id": uid(), "date": iso(day + dt.timedelta(days=1)), "amount": 300.00, "category": "Other",
               "note": "Transfer to Savings", "bankKey": f"chk|{uid()}", "merchant": "transfer to savings",
               "excluded": True, "excludedReason": "Transfer or card payment"})

credits, stubs = [], []
pay_day = now - dt.timedelta(days=6)
for i in range(5):
    d = pay_day - dt.timedelta(days=14 * i)
    credits.append({"id": f"chk|pay{i}", "date": iso(d), "amount": 2600.00,
                    "description": "NORTHWIND LOGISTICS PAYROLL DIR DEP", "accountName": "Everyday Checking"})
    if i < 3:
        stubs.append({"id": uid(), "payDate": iso(d), "gross": 3420.00, "net": 2600.00, "source": f"stub-{i}.pdf"})

cats = ["Groceries", "Gas", "Dining Out", "Shopping", "Entertainment", "Subscriptions", "Health", "Other"]
data = {
    "setupDone": True,
    "payAmount": 2600, "grossPayAmount": 3420, "payFrequency": "biweekly",
    "incomeSource": "auto",
    "savingsPerMonth": 400,
    "bills": [
        {"id": uid(), "name": "Rent", "amount": 1250, "isCarCost": False},
        {"id": uid(), "name": "Car payment", "amount": 420, "isCarCost": True},
        {"id": uid(), "name": "Car insurance", "amount": 165, "isCarCost": True},
        {"id": uid(), "name": "Phone", "amount": 55, "isCarCost": False},
        {"id": uid(), "name": "Internet", "amount": 60, "isCarCost": False},
    ],
    "categories": [{"id": uid(), "name": c, "weeklyLimit": 0} for c in cats],
    "transactions": tx,
    "payStubs": stubs,
    "bankConnected": True,
    "bankLastSync": iso(dt.datetime.utcnow() - dt.timedelta(minutes=12)),
    "bankAccounts": [
        {"id": "chk", "name": "Everyday Checking", "institution": "Demo Credit Union", "balance": 3482.17, "included": True},
        {"id": "sav", "name": "High-Yield Savings", "institution": "Demo Credit Union", "balance": 9215.40, "included": False},
        {"id": "cc", "name": "Rewards Card", "institution": "Demo Credit Union", "balance": -412.88, "included": True},
    ],
    "bankCredits": credits,
    "carPlan": {"price": 34000, "downPayment": 3000, "tradeIn": 0, "salesTaxPct": 7, "aprPct": 6.9,
                "termMonths": 60, "insurance": 140, "gas": 160, "maintenance": 50, "registrationYearly": 150,
                "minWeeklyBuffer": 50, "spendingSource": "tracked"},
    "carFund": {"target": 3000, "saved": 1350, "monthly": 250},
    "alertsEnabled": False,
    "showMenuBarItem": False,
    "showDesktopWidget": False,
}

out = sys.argv[1]
with open(f"{out}/data.json", "w") as f:
    json.dump(data, f)
print(f"Wrote demo data with {len(tx)} transactions to {out}/data.json")
