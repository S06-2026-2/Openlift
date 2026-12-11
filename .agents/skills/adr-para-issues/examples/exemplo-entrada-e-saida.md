# Exemplo — ADR para issues

## Entrada

> Use a skill `adr-para-issues` no ADR-0014 (recordes pessoais calculados no backend). Só backend.

## Saída (resumo)

| Nº | Título | Depende de | Skill |
|---|---|---|---|
| 01 | feat(api): adicionar schemas de recordes pessoais | nada | criar-endpoint-fastapi |
| 02 | feat(api): calcular recordes pessoais no stats_service | 01 | generate-tests |
| 03 | feat(api): expor GET /stats/records | 01, 02 | criar-endpoint-fastapi |

Decisões em aberto: nenhuma. Aviso: "As issues dependem da aprovação do ADR" (status `Proposto`).

## Arquivo gerado: `docs/backlog/adr-0014/02-servico-recordes.md`

```markdown
---
title: "feat(api): calcular recordes pessoais no stats_service"
labels: [backend]
issue:
---

**Contexto:** ADR-0014, RF-17, RN-02. Regra de negócio dos recordes; a rota vem na issue 03.

**Depende de:** {{ref:01}}

**Pronto quando:**
- [ ] `estimate_1rm(weight, reps)` (Epley, 1 casa decimal)
- [ ] `personal_records(db, user, exercise_id=None)` ignora aquecimento e filtra pelo usuário
- [ ] Testes: Epley, aquecimento ignorado, isolamento entre usuários, sem treinos

**Arquivos prováveis:** api/app/services/stats_service.py, api/tests/test_stats.py

**Skill a usar:** generate-tests

**Fora do escopo:** rota, migration, cache

**Verificação:** `cd api && ruff check . && black --check . && mypy . && pytest --cov=app`
```
