"""Tests for the repeatable demo account and workout seed (Sprint 5)."""

from collections.abc import Iterator
from contextlib import contextmanager
from datetime import date, timedelta

import pytest
from sqlalchemy import select
from sqlalchemy.orm import Session

from app import cli
from app.core.security import verify_password
from app.domain.models.exercise import Exercise
from app.domain.models.set import WorkoutSet
from app.domain.models.shared_event import SharedEvent
from app.domain.models.user import User
from app.domain.models.workout import Workout
from app.services import stats_service


def _session_factory(db_session: Session):
    @contextmanager
    def session() -> Iterator[Session]:
        yield db_session

    return session


def test_seed_demo_requires_password_before_opening_database(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.delenv("DEMO_PASSWORD", raising=False)
    monkeypatch.setattr(
        "app.infra.db.session.SessionLocal",
        lambda: pytest.fail("database must not be opened without DEMO_PASSWORD"),
    )

    exit_code = cli.main(["seed-demo"])

    assert exit_code == 1
    assert "DEMO_PASSWORD" in capsys.readouterr().err


def test_seed_demo_creates_two_accounts_and_six_weeks_of_private_workouts(
    db_session: Session, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("DEMO_PASSWORD", "demo-test-password")
    monkeypatch.setattr("app.infra.db.session.SessionLocal", _session_factory(db_session))

    exit_code = cli.main(["seed-demo"])

    assert exit_code == 0
    accounts = list(
        db_session.scalars(
            select(User).where(User.email.in_(["demo-a@openlift.dev", "demo-b@openlift.dev"]))
        )
    )
    assert {account.email for account in accounts} == {
        "demo-a@openlift.dev",
        "demo-b@openlift.dev",
    }
    assert all(
        verify_password("demo-test-password", account.hashed_password) for account in accounts
    )

    exercises = list(db_session.scalars(select(Exercise)))
    assert len(exercises) >= 30
    exercise_group = {exercise.id: exercise.muscle_group.name for exercise in exercises}
    for account in accounts:
        groups_seen: set[str] = set()
        workouts = list(db_session.scalars(select(Workout).where(Workout.user_id == account.id)))
        assert len(workouts) >= 18
        assert min(workout.date for workout in workouts) <= date.today() - timedelta(days=35)
        assert max(workout.date for workout in workouts) >= date.today() - timedelta(days=1)
        for workout in workouts:
            assert workout.visibility == "private"
            assert workout.publish_status == "local"
            sets = list(
                db_session.scalars(select(WorkoutSet).where(WorkoutSet.workout_id == workout.id))
            )
            assert sets
            assert all(0 <= item.weight_kg <= 1000 for item in sets)
            assert all(1 <= item.reps <= 500 for item in sets)
            assert all(item.set_type == "normal" for item in sets)
            groups_seen.update(exercise_group[item.exercise_id] for item in sets)
        assert len(groups_seen) >= 6
        summary = stats_service.volume_stats(db_session, account, "week", 8, date.today())
        heatmap = stats_service.heatmap(
            db_session, account, date.today() - timedelta(days=41), date.today()
        )
        assert summary.total_volume > 0
        assert summary.streak_days > 0
        assert heatmap.cells
    assert list(db_session.scalars(select(SharedEvent))) == []


def test_seed_demo_is_idempotent_and_preserves_existing_account_password(
    db_session: Session, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("DEMO_PASSWORD", "demo-test-password")
    monkeypatch.setattr("app.infra.db.session.SessionLocal", _session_factory(db_session))

    assert cli.main(["seed-demo"]) == 0
    first_workout_count = len(list(db_session.scalars(select(Workout))))
    demo_a = db_session.scalar(select(User).where(User.email == "demo-a@openlift.dev"))
    assert demo_a is not None
    original_password_hash = demo_a.hashed_password

    assert cli.main(["seed-demo"]) == 0

    assert len(list(db_session.scalars(select(User)))) == 2
    assert len(list(db_session.scalars(select(Workout)))) == first_workout_count
    assert demo_a.hashed_password == original_password_hash
