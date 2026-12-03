"""Cria contas e treinos privados para a demonstração local."""

from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.domain.models.exercise import Exercise
from app.domain.models.user import User
from app.domain.models.workout import Workout
from app.domain.schemas.workout import SetIn, WorkoutIn
from app.infra.db.seed import seed_exercises
from app.services import auth_service, workout_service
from app.services.workout_service import WorkoutFilters

DEMO_EMAILS = ("demo-a@openlift.dev", "demo-b@openlift.dev")
_PROGRAM: dict[int, tuple[tuple[str, Decimal, int], ...]] = {
    0: (
        ("Supino reto", Decimal("70"), 8),
        ("Tríceps pulley", Decimal("25"), 10),
        ("Elevação lateral", Decimal("10"), 12),
    ),
    2: (
        ("Puxada frontal", Decimal("55"), 10),
        ("Remada curvada", Decimal("50"), 8),
        ("Rosca direta", Decimal("25"), 10),
    ),
    4: (
        ("Agachamento livre", Decimal("80"), 8),
        ("Mesa flexora", Decimal("35"), 10),
        ("Elevação pélvica", Decimal("75"), 10),
        ("Panturrilha em pé", Decimal("40"), 12),
    ),
}
_SETS_PER_EXERCISE = 3


@dataclass(frozen=True)
class DemoSeedResult:
    accounts_created: int
    workouts_created: int
    workouts_existing: int


def _get_or_create_user(db: Session, email: str, password: str) -> tuple[User, bool]:
    user = db.scalar(select(User).where(User.email == email))
    if user is not None:
        return user, False
    return auth_service.register_user(db, email, password), True


def _workout_dates(today: date) -> list[date]:
    start = today - timedelta(days=41)
    dates = [
        start + timedelta(days=offset)
        for offset in range(42)
        if (start + timedelta(days=offset)).weekday() in _PROGRAM
    ]
    if not dates or today - dates[-1] > timedelta(days=1):
        dates.append(today)
    return sorted(dates)


def _sets_for_date(day: date, exercises: dict[str, Exercise], account_index: int) -> list[SetIn]:
    program = _PROGRAM.get(day.weekday())
    if program is None:
        program = _PROGRAM[day.weekday() % 2 * 2]
    progression = day.isocalendar().week % 6
    offset = Decimal(account_index * 5 + progression * 2)
    return [
        SetIn(
            exercise_id=exercises[name].id,
            reps=reps,
            weight_kg=weight + offset,
            rpe=Decimal("8"),
            set_type="normal",
        )
        for name, weight, reps in program
        for _ in range(_SETS_PER_EXERCISE)
    ]


def _matches_demo_workout(workout: Workout, expected: list[SetIn]) -> bool:
    actual = sorted(
        (item.exercise_id, item.reps, item.weight_kg, item.rpe, item.set_type)
        for item in workout.sets
    )
    wanted = sorted(
        (item.exercise_id, item.reps, item.weight_kg, item.rpe, item.set_type) for item in expected
    )
    return workout.visibility == "private" and actual == wanted


def seed_demo(db: Session, password: str, today: date | None = None) -> DemoSeedResult:
    """Seed two demo users and six weeks of private workouts, safely repeatable."""
    anchor = today or date.today()
    seed_exercises(db)
    exercises = {exercise.name: exercise for exercise in db.scalars(select(Exercise))}
    accounts_created = 0
    workouts_created = 0
    workouts_existing = 0

    for account_index, email in enumerate(DEMO_EMAILS):
        user, created = _get_or_create_user(db, email, password)
        accounts_created += int(created)
        for day in _workout_dates(anchor):
            sets = _sets_for_date(day, exercises, account_index)
            existing, _ = workout_service.list_workouts(
                db,
                user,
                WorkoutFilters(date_from=day, date_to=day),
                limit=100,
                offset=0,
            )
            if any(_matches_demo_workout(workout, sets) for workout in existing):
                workouts_existing += 1
                continue
            workout_service.create_workout(
                db,
                user,
                WorkoutIn(date=day, visibility="private", sets=sets),
            )
            workouts_created += 1

    return DemoSeedResult(accounts_created, workouts_created, workouts_existing)
