"""Unit tests: call the app in memory (no server, no network) with FastAPI's TestClient."""

from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health_returns_ok():
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_version_without_build_info_falls_back(monkeypatch):
    # monkeypatch = pytest helper that changes env vars for this test only, then restores them.
    monkeypatch.delenv("APP_VERSION", raising=False)
    monkeypatch.delenv("GIT_SHA", raising=False)

    response = client.get("/version")

    assert response.json() == {"version": "dev", "commit": "unknown"}


def test_version_reads_build_info_from_env(monkeypatch):
    monkeypatch.setenv("APP_VERSION", "1.2.3")
    monkeypatch.setenv("GIT_SHA", "abc1234")

    response = client.get("/version")

    assert response.json() == {"version": "1.2.3", "commit": "abc1234"}
