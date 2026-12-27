"""Playwright UI tests for the main EcoBuild flows: landing, sign-up, login, leaderboard."""
import os
import uuid

import pytest
from playwright.sync_api import Page, expect

BASE = os.environ.get("BASE_URL", "http://localhost:8088").rstrip("/")
REPORTS = os.environ.get("REPORT_DIR", "/reports")
USER = f"pw_{uuid.uuid4().hex[:8]}"
PASSWORD = f"Pw#{uuid.uuid4().hex[:10]}"


def test_1_landing_page(page: Page):
    page.goto(f"{BASE}/index.html")
    expect(page.locator("button[onclick^=openModal][onclick*=loginModal]")).to_be_visible()
    expect(page.locator(".btn-signup")).to_be_visible()


def test_2_signup(page: Page):
    page.goto(f"{BASE}/signup.html")
    for field, value in {"fullName": "Playwright Mayor", "username": USER,
                         "email": f"{USER}@ecobuild.test", "password": PASSWORD,
                         "confirmPassword": PASSWORD}.items():
        page.fill(f"#{field}", value)
    page.click("form button[type=submit]")
    expect(page.locator("#messageBox")).to_contain_text("Account created")


def login(page: Page, password: str):
    page.goto(f"{BASE}/index.html")
    page.click("button[onclick^=openModal][onclick*=loginModal]")
    page.fill("#loginModal #username", USER)
    page.fill("#loginModal #password", password)
    page.click("#loginModal button[type=submit]")


def test_3_wrong_password(page: Page):
    login(page, "not-the-password")
    expect(page.locator("#loginMsg")).to_contain_text("Invalid username or password")


def test_4_login_opens_home(page: Page):
    login(page, PASSWORD)
    page.wait_for_url("**/home.html")
    page.screenshot(path=f"{REPORTS}/home-after-login.png")


def test_5_leaderboard(page: Page):
    page.goto(f"{BASE}/leaderboard.html")
    expect(page.locator("#boardList")).to_contain_text("Mayor")
    page.screenshot(path=f"{REPORTS}/leaderboard.png")
