"""Estrutura das skills em `.agents/skills/` (AGENTS.md, seção Skills).

Cada skill é uma pasta com `SKILL.md` (frontmatter `name` igual ao nome da
pasta e `description` preenchida) e ao menos um exemplo em `examples/`.
As skills de backlog também precisam trazer as seções que o fluxo exige.

Fora do CI (ex.: container da API, que só monta `api/`), a pasta das skills não
existe e o módulo inteiro é pulado.
"""

import re
from pathlib import Path

import pytest

SKILLS_DIR = Path(__file__).resolve().parents[2] / ".agents" / "skills"

pytestmark = pytest.mark.skipif(not SKILLS_DIR.is_dir(), reason="pasta .agents/skills ausente")

SKILLS = sorted(p.parent for p in SKILLS_DIR.glob("*/SKILL.md"))


def _frontmatter(text: str) -> dict[str, str]:
    """Lê `name` e `description` do frontmatter (aceita descrição em bloco `>-`)."""
    match = re.match(r"^---\n(.*?)\n---\n", text, re.DOTALL)
    assert match, "SKILL.md sem frontmatter"
    campos: dict[str, str] = {}
    for chave, valor in re.findall(
        r"^(\w[\w-]*):[ \t]*(.*?)(?=^\w[\w-]*:|\Z)", match.group(1), re.DOTALL | re.MULTILINE
    ):
        campos[chave] = re.sub(r"^[>|][+-]?\s*", "", valor.strip()).strip()
    return campos


@pytest.mark.parametrize("skill", SKILLS, ids=lambda p: p.name)
def test_skill_tem_frontmatter_e_exemplo(skill: Path) -> None:
    meta = _frontmatter((skill / "SKILL.md").read_text(encoding="utf-8"))

    assert meta.get("name") == skill.name
    assert len(meta.get("description", "")) >= 30
    examples = skill / "examples"
    assert examples.is_dir() and any(examples.iterdir()), "skill sem exemplo"


def test_skills_de_backlog_existem_e_tem_as_secoes_do_fluxo() -> None:
    planejar = (SKILLS_DIR / "adr-para-issues" / "SKILL.md").read_text(encoding="utf-8")
    publicar = (SKILLS_DIR / "publicar-issues-github" / "SKILL.md").read_text(encoding="utf-8")

    for trecho in ("no máximo 6 issues", "docs/backlog/adr-NNNN", "{{ref:NN}}", "Pronto quando"):
        assert trecho in planejar, trecho
    for trecho in ("Dry run", "confirmação explícita", "gh issue create", "issue: #N"):
        assert trecho in publicar, trecho
