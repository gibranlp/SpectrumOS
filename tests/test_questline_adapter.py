import hashlib
import json
import os
import subprocess
import sys
import tempfile
import importlib.machinery
import importlib.util
from pathlib import Path
from datetime import date, timedelta
import sqlite3
import unittest
import uuid
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
LOADER = importlib.machinery.SourceFileLoader("questline_adapter", str(ROOT / "scripts/questline-adapter"))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
ADAPTER = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(ADAPTER)


class QuestlineAccountTests(unittest.TestCase):
    def setUp(self):
        self.connection = sqlite3.connect(":memory:")
        self.addCleanup(self.connection.close)
        self.connection.row_factory = sqlite3.Row
        self.connection.executescript("""
            CREATE TABLE projects (id TEXT, name TEXT, archived INTEGER, completed INTEGER);
            CREATE TABLE campaign_treasury (campaign_id TEXT, currency_code TEXT);
            CREATE TABLE treasury_accounts (id TEXT, campaign_id TEXT, name TEXT, kind TEXT, is_default INTEGER);
            CREATE TABLE ledger_entries (campaign_id TEXT, account_id TEXT, transfer_account_id TEXT,
                                         entry_type TEXT, status TEXT, amount_minor INTEGER);
        """)
        self.campaign = "12345678-1234-5678-1234-567812345678"
        digest = hashlib.sha256(b"treasury-account:" + uuid.UUID(self.campaign).bytes + b"Spending").digest()
        self.spending = str(uuid.UUID(bytes=digest[:16], version=5))
        self.connection.execute("INSERT INTO projects VALUES (?, 'Home', 0, 0)", (self.campaign,))
        self.connection.execute("INSERT INTO campaign_treasury VALUES (?, 'MXN')", (self.campaign,))
        for account_id, name, kind in ((self.spending, "Spending", "Spending"), ("savings", "Savings", "Savings"), ("cash", "Cash", "Cash")):
            self.connection.execute("INSERT INTO treasury_accounts VALUES (?, ?, ?, ?, 1)", (account_id, self.campaign, name, kind))

    def entry(self, kind, status, amount, source=None, destination=None):
        self.connection.execute("INSERT INTO ledger_entries VALUES (?, ?, ?, ?, ?, ?)",
                                (self.campaign, source, destination, kind, status, amount))

    def test_balances_follow_questline_status_and_transfer_rules(self):
        self.entry("Income", "Approved", 10000)
        self.entry("Income", "Paid", 2000)
        self.entry("Expense", "Paid", 1500)
        self.entry("Transfer", "Paid", 3000, self.spending, "savings")
        self.entry("Transfer", "Paid", 500, "savings", "cash")
        for kind in ("Income", "Expense", "Transfer", "Adjustment"):
            for status in ("Planned", "Cancelled"):
                self.entry(kind, status, 90000, self.spending, "savings")
        self.entry("Expense", "Approved", 90000)
        self.entry("Transfer", "Approved", 90000, self.spending, "savings")
        self.entry("Adjustment", "Paid", 90000)
        accounts = ADAPTER.account_balances(self.connection)
        self.assertEqual({a["name"]: a["balance_minor"] for a in accounts},
                         {"Spending": 7500, "Savings": 2500, "Cash": 500})
        self.assertTrue(all(a["currency_code"] == "MXN" and a["campaign"] == "Home" for a in accounts))

    def test_full_history_zero_accounts_and_negative_balances(self):
        for _ in range(40):
            self.entry("Expense", "Paid", 100)
        accounts = ADAPTER.account_balances(self.connection)
        self.assertEqual({a["name"]: a["balance_minor"] for a in accounts},
                         {"Spending": -4000, "Savings": 0, "Cash": 0})
        self.connection.execute("UPDATE projects SET archived = 1")
        self.assertEqual(ADAPTER.account_balances(self.connection), [])

    def test_accounts_expose_custom_flags_and_savings_terms(self):
        self.connection.executescript("""
            ALTER TABLE treasury_accounts ADD COLUMN version INTEGER DEFAULT 1;
            ALTER TABLE treasury_accounts ADD COLUMN savings_status TEXT DEFAULT 'Available';
            ALTER TABLE treasury_accounts ADD COLUMN interest_rate_bps INTEGER DEFAULT 0;
            ALTER TABLE treasury_accounts ADD COLUMN interest_period TEXT DEFAULT 'Annual';
            UPDATE treasury_accounts SET is_default=0,name='My investment',savings_status='Invested',
                interest_rate_bps=1250,interest_period='Annual',version=3 WHERE id='savings';
        """)
        accounts=ADAPTER.account_balances(self.connection)
        user=next(account for account in accounts if account['id']=='savings')
        self.assertEqual(user['is_default'],0)
        self.assertEqual(user['version'],3)
        self.assertEqual((user['savings_status'],user['interest_rate_bps'],user['interest_period']),('Invested',1250,'Annual'))
        self.assertEqual(next(account for account in accounts if account['id']==self.spending)['is_default'],1)

    def test_old_profile_without_account_table(self):
        self.connection.execute("DROP TABLE treasury_accounts")
        self.assertEqual(ADAPTER.account_balances(self.connection), [])

    def test_snapshot_keeps_entries_from_campaigns_outside_recent_thirty(self):
        self.connection.executescript("""
            ALTER TABLE projects ADD COLUMN is_shared INTEGER DEFAULT 0;
            ALTER TABLE ledger_entries ADD COLUMN id TEXT;
            ALTER TABLE ledger_entries ADD COLUMN title TEXT;
            ALTER TABLE ledger_entries ADD COLUMN currency_code TEXT DEFAULT 'MXN';
            ALTER TABLE ledger_entries ADD COLUMN created_at INTEGER;
            CREATE TABLE notes (id TEXT, project_id TEXT, title TEXT, markdown_content TEXT, updated_at INTEGER);
            CREATE TABLE tasks (id TEXT, project_id TEXT, title TEXT, description TEXT, priority TEXT,
                                due_date TEXT, completed INTEGER, parent_task_id TEXT, created_at INTEGER, recurrence TEXT);
            CREATE TABLE zen_tree (stage INTEGER, growth INTEGER, health INTEGER, water_today INTEGER,
                                   last_watered TEXT, total_waterings INTEGER);
            INSERT INTO projects VALUES ('older', 'Older campaign', 0, 0, 0);
        """)
        for index in range(41):
            self.connection.execute("""
                INSERT INTO ledger_entries (id, campaign_id, title, entry_type, status, amount_minor, created_at)
                VALUES (?, ?, 'Income', 'Income', 'Paid', 100, ?)
            """, (str(index), "older" if index == 0 else self.campaign, index))
        snapshot = ADAPTER.snapshot(self.connection)
        self.assertEqual(len(snapshot["entries"]), 41)
        self.assertEqual(snapshot["entries"][-1]["campaign"], "Older campaign")
        self.assertEqual(snapshot["entries"][0]["id"], "40")
        for column in ("category_id", "description", "due_date", "payment_date", "vendor_source",
                       "related_task_id", "notes", "attachment_ref", "recurrence", "custom_recurrence"):
            self.connection.execute(f"ALTER TABLE ledger_entries ADD COLUMN {column} TEXT")
        self.connection.executescript("""
            CREATE TABLE ledger_categories (id TEXT, campaign_id TEXT, name TEXT, entry_type TEXT);
            INSERT INTO ledger_categories VALUES ('food', 'older', 'Food', 'Expense');
            UPDATE ledger_entries SET account_id='cash', transfer_account_id='savings', category_id='food',
                description='Description', notes='Keep notes', due_date='2026-10-21', payment_date='2026-10-20',
                vendor_source='Store', related_task_id='task', attachment_ref='receipt.pdf', recurrence='Monthly',
                custom_recurrence=NULL WHERE id='40';
        """)
        snapshot = ADAPTER.snapshot(self.connection)
        entry = snapshot["entries"][0]
        self.assertEqual(entry["account_id"], "cash")
        self.assertEqual(entry["transfer_account_id"], "savings")
        self.assertEqual(entry["category_id"], "food")
        self.assertEqual(entry["notes"], "Keep notes")
        self.assertEqual(entry["attachment_ref"], "receipt.pdf")
        self.assertEqual(entry["recurrence"], "Monthly")
        self.assertEqual(snapshot["categories"], [{"id":"food","campaign_id":"older","name":"Food","entry_type":"Expense"}])

    def test_uninitialized_campaign_choices_are_read_only_and_stable(self):
        self.connection.execute('DELETE FROM campaign_treasury')
        snapshot={"campaigns":[{"id":self.campaign,"name":"Home","is_shared":False}],"accounts":[],"categories":[]}
        templates={"accounts":[{"name":"Spending","kind":"Spending"}],
                   "categories":[{"name":"Food","entry_type":"Expense"}]}
        before=self.connection.total_changes
        ADAPTER.treasury_defaults(self.connection,snapshot,templates)
        self.assertEqual(self.connection.total_changes,before)
        self.assertEqual(snapshot["accounts"][0]["id"],self.spending)
        digest=hashlib.sha256(uuid.UUID(self.campaign).bytes+b"Food").digest()
        self.assertEqual(snapshot["categories"][0]["id"],str(uuid.UUID(bytes=digest[:16],version=5)))
        self.assertEqual(snapshot["accounts"][0]["balance_minor"],0)
        self.connection.execute("INSERT INTO campaign_treasury VALUES (?, 'MXN')",(self.campaign,))
        current={"campaigns":snapshot["campaigns"],"accounts":[],"categories":[]}
        ADAPTER.treasury_defaults(self.connection,current,templates)
        self.assertEqual(current["accounts"],[])
        self.assertEqual(current["categories"],[])



class QuestlineChronicleTests(unittest.TestCase):
    def test_daily_logs_keep_campaign_content_author_and_full_history(self):
        with sqlite3.connect(":memory:") as connection:
            connection.row_factory = sqlite3.Row
            connection.executescript("""
                CREATE TABLE projects (id TEXT, name TEXT);
                CREATE TABLE journal_entries (id TEXT, project_id TEXT, entry_date TEXT,
                                             content TEXT, created_at TEXT, author_username TEXT);
                INSERT INTO projects VALUES ('alpha', 'Alpha'), ('beta', 'Beta');
            """)
            for index in range(41):
                connection.execute("INSERT INTO journal_entries VALUES (?, ?, ?, ?, ?, ?)",
                                   (str(index), "beta" if index == 0 else "alpha", "2026-10-19",
                                    "Daily log\nSecond line", f"2026-10-19T12:00:{index:02}", "Igor"))
            items = ADAPTER.chronicles(connection)
            self.assertEqual(len(items), 41)
            self.assertEqual(items[0]["id"], "40")
            self.assertEqual(items[-1]["project_id"], "beta")
            self.assertEqual(items[-1]["campaign"], "Beta")
            self.assertEqual(items[0]["description"], "Daily log\nSecond line")
            self.assertEqual(items[0]["author_username"], "Igor")
            self.assertEqual(items[0]["title"], "2026-10-19")

    def test_older_profiles_without_journals_or_authors_remain_readable(self):
        with sqlite3.connect(":memory:") as connection:
            connection.row_factory = sqlite3.Row
            self.assertEqual(ADAPTER.chronicles(connection), [])
            connection.executescript("""
                CREATE TABLE projects (id TEXT, name TEXT);
                CREATE TABLE journal_entries (id TEXT, project_id TEXT, entry_date TEXT,
                                             content TEXT, created_at TEXT);
                INSERT INTO journal_entries VALUES ('log', 'missing', '2026-10-19', 'Log', '2026-10-19');
            """)
            item = ADAPTER.chronicles(connection)[0]
            self.assertEqual(item["author_username"], "")
            self.assertEqual(item["campaign"], "Unfiled")


class QuestlineBinarySelectionTests(unittest.TestCase):
    def test_helpers_use_explicit_binary_override_instead_of_home_or_path(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            local = home / ".local/bin/questline"
            packaged = home / "system-bin/questline"
            kitty = packaged.parent / "ghostty"
            for binary, marker in ((local, "local"), (packaged, "packaged")):
                binary.parent.mkdir(parents=True, exist_ok=True)
                binary.write_text(
                    f"#!{sys.executable}\nimport json, sys\n"
                    f"if sys.argv[1] == '--help': print('{('shell-action shell-tree' if marker == 'local' else 'legacy help')}')\n"
                    f"else: print(json.dumps({{'source': '{marker}'}}))\n"
                )
                binary.chmod(0o755)
            kitty.write_text(f"#!{sys.executable}\nimport json, sys\nprint(json.dumps(sys.argv[1:]))\n")
            kitty.chmod(0o755)
            environment = {**os.environ, "HOME": str(home), "QUESTLINE_STORAGE_DIR": str(home / "profile"),
                           "PATH": str(packaged.parent) + ":/usr/bin"}
            for expected in (local, packaged):
                environment["SPECTRUM_QUESTLINE_BINARY"] = str(expected)
                state = json.loads(subprocess.check_output(
                    [str(ROOT / "scripts/questline-adapter"), "--json"], env=environment, text=True))
                self.assertEqual(state["actions_available"], expected == local)
                self.assertEqual(state["tree_available"], expected == local)
                result = json.loads(subprocess.check_output(
                    [sys.executable, str(ROOT / "scripts/questline-action"), '{"action":"probe"}'], env=environment, text=True))
                self.assertEqual(result["source"], "local" if expected == local else "packaged")
                opened = json.loads(subprocess.check_output(
                    [str(ROOT / "scripts/questline-open")], env=environment, text=True))
                self.assertEqual(opened, ["--class=com.spectrumos.questline", "-e", "/usr/bin/env", "SPECTRUM_STASH_PLAYER=1", str(expected)])
            environment.pop("SPECTRUM_QUESTLINE_BINARY")
            default_open = subprocess.run(
                [str(ROOT / "scripts/questline-open")], env=environment, capture_output=True, text=True)
            if Path("/usr/bin/questline").is_file() and os.access("/usr/bin/questline", os.X_OK):
                self.assertEqual(default_open.returncode, 0)
                self.assertEqual(json.loads(default_open.stdout), ["--class=com.spectrumos.questline", "-e", "/usr/bin/env", "SPECTRUM_STASH_PLAYER=1", "/usr/bin/questline"])
            else:
                self.assertEqual(default_open.returncode, 1)
                self.assertIn("Questline is not installed.", default_open.stderr)
            environment["SPECTRUM_QUESTLINE_BINARY"] = str(home / "missing")
            state = json.loads(subprocess.check_output(
                [str(ROOT / "scripts/questline-adapter"), "--json"], env=environment, text=True))
            self.assertFalse(state["installed"])
            result = subprocess.run(
                [str(ROOT / "scripts/questline-open")], env=environment, capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)


class QuestlineHeroTests(unittest.TestCase):
    def test_profile_reads_only_public_character_fields_and_statistics(self):
        connection = sqlite3.connect(":memory:")
        self.addCleanup(connection.close)
        connection.row_factory = sqlite3.Row
        connection.executescript("""
            CREATE TABLE users (username TEXT, class TEXT, level INTEGER, xp INTEGER, created_at TEXT,
                                specialization TEXT, private_key TEXT);
            INSERT INTO users VALUES ('Hero', 'Code Warlock', 10, 120, '2026-01-01', 'Bug Hunter', 'secret');
            CREATE TABLE streaks (current_streak INTEGER, best_streak INTEGER);
            INSERT INTO streaks VALUES (3, 12);
            CREATE TABLE notes (id TEXT);
            INSERT INTO notes VALUES ('note');
            CREATE TABLE tasks (completed INTEGER, parent_task_id TEXT);
            INSERT INTO tasks VALUES (1, NULL), (0, NULL), (1, 'parent');
        """)
        hero = ADAPTER.hero_profile(connection)
        self.assertEqual(hero["username"], "Hero")
        self.assertEqual(hero["xp"], 120)
        self.assertEqual(hero["specialization"], "Bug Hunter")
        self.assertEqual(hero["tasks_completed"], 1)
        self.assertEqual(hero["scrolls_written"], 1)
        self.assertEqual(hero["current_streak"], 3)
        self.assertNotIn("private_key", hero)
        connection.execute("ALTER TABLE users DROP COLUMN specialization")
        self.assertIsNone(ADAPTER.hero_profile(connection)["specialization"])
        connection.execute("DELETE FROM users")
        self.assertIsNone(ADAPTER.hero_profile(connection))

    def test_missing_profile_is_supported(self):
        with sqlite3.connect(":memory:") as connection:
            self.assertIsNone(ADAPTER.hero_profile(connection))


class QuestlineSidequestTests(unittest.TestCase):
    def test_daily_progress_and_frequency_are_read_without_hiding_completed_items(self):
        connection = sqlite3.connect(":memory:")
        self.addCleanup(connection.close)
        connection.row_factory = sqlite3.Row
        self.assertEqual(ADAPTER.sidequests(connection), [])
        connection.executescript("""
            CREATE TABLE rituals (id TEXT, name TEXT, description TEXT, frequency TEXT, reward_xp INTEGER, daily_target INTEGER);
            CREATE TABLE ritual_history (ritual_id TEXT, completed_date TEXT, completion_count INTEGER);
            INSERT INTO rituals VALUES ('water', 'Water', 'Drink water', '3x Daily', 20, 3),
                                       ('exercise', 'Exercise', NULL, 'Daily', 10, 1);
        """)
        connection.executemany("INSERT INTO ritual_history VALUES (?, ?, ?)", [
            ("water", date.today().isoformat(), 2),
            ("exercise", date.today().isoformat(), 1),
            ("water", (date.today() - timedelta(days=1)).isoformat(), 3)])
        items = ADAPTER.sidequests(connection)
        self.assertEqual([item["title"] for item in items], ["Exercise", "Water"])
        self.assertEqual([item["completion_count"] for item in items], [1, 2])
        self.assertEqual([item["current_streak"] for item in items], [1, 1])
        self.assertEqual(items[1]["daily_target"], 3)
        self.assertEqual(items[1]["reward_xp"], 20)
        connection.execute("INSERT INTO ritual_history VALUES (?, ?, ?)", ("water", (date.today() - timedelta(days=2)).isoformat(), 3))
        self.assertEqual(ADAPTER.sidequests(connection)[1]["current_streak"], 2)
        connection.execute("UPDATE ritual_history SET completion_count = 3 WHERE ritual_id = 'water' AND completed_date = ?", (date.today().isoformat(),))
        self.assertEqual(ADAPTER.sidequests(connection)[1]["current_streak"], 3)
        connection.execute("UPDATE ritual_history SET completion_count = 0 WHERE ritual_id = 'water' AND completed_date = ?", ((date.today() - timedelta(days=1)).isoformat(),))
        self.assertEqual(ADAPTER.sidequests(connection)[1]["current_streak"], 1)
        connection.execute("DROP TABLE ritual_history")
        self.assertTrue(all(item["completion_count"] == 0 for item in ADAPTER.sidequests(connection)))


class QuestlineTreeTests(unittest.TestCase):
    def test_tree_canvas_receives_colored_rows_with_blank_vertical_padding_removed(self):
        rows = [[{"text": "   ", "color": None}],
                [{"text": " *", "color": "#00ff00"}, {"text": "|", "color": None}],
                [{"text": "   ", "color": None}]]
        result = subprocess.CompletedProcess([], 0, json.dumps({"rows": rows}), "")
        tree = {"growth": 42, "stage": 3, "health": 80}
        with patch.object(ADAPTER.subprocess, "run", return_value=result) as run:
            ADAPTER.render_tree("/usr/bin/questline", tree)
        self.assertEqual(tree["bonsai_rows"], [rows[1]])
        request = json.loads(run.call_args.args[0][2])
        self.assertEqual(request, {"rows": 25, "cols": 60, "seed": 42, "stage": 3, "health": 80})

    def test_missing_tree_renderer_does_not_create_canvas_content(self):
        tree = {"growth": 0, "stage": 1, "health": 100}
        with patch.object(ADAPTER.subprocess, "run", side_effect=OSError("unavailable")):
            ADAPTER.render_tree("/usr/bin/questline", tree)
        self.assertNotIn("bonsai_rows", tree)


if __name__ == "__main__":
    unittest.main()
